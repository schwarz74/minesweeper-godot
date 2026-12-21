class_name FriendCode
extends RefCounted

## Encodes and decodes local multiplayer host info (IPv4, port, lobby pin)
## into a compact, human-readable 12-character Friend Code (XXXX-XXXX-XXXX).
##
## Bit layout (60 bits total = 12 Base32 symbols):
##   bits 59..52 (8 bits): lobby pin (0..255)
##   bits 51..20 (32 bits): obfuscated IPv4 bytes
##   bits 19..4  (16 bits): obfuscated port (big-endian)
##   bits 3..0   (4 bits): checksum over un-obfuscated payload + pin

const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LENGTH := 12
const DEFAULT_PORT := 24565


static func encode(ip: String, port: int, pin: int) -> String:
	var octets := _parse_ipv4(ip)
	if octets.is_empty():
		return ""
	if port < 1 or port > 65535:
		return ""

	var p := pin & 0xFF
	var payload: Array[int] = [
		octets[0],
		octets[1],
		octets[2],
		octets[3],
		(port >> 8) & 0xFF,
		port & 0xFF,
	]
	var checksum := _compute_checksum(payload, p)

	var enc: Array[int] = []
	for i in range(6):
		enc.append(payload[i] ^ _mask_byte(p, i))

	var bits: int = 0
	bits = (bits << 8) | p
	for i in range(6):
		bits = (bits << 8) | enc[i]
	bits = (bits << 4) | checksum

	var raw_chars: PackedStringArray = PackedStringArray()
	raw_chars.resize(CODE_LENGTH)
	for i in range(CODE_LENGTH - 1, -1, -1):
		var symbol_idx := bits & 0x1F
		raw_chars[i] = ALPHABET.substr(symbol_idx, 1)
		bits = bits >> 5

	var joined := "".join(raw_chars)
	return "%s-%s-%s" % [joined.substr(0, 4), joined.substr(4, 4), joined.substr(8, 4)]


static func decode(input_text: String) -> Dictionary:
	var trimmed := input_text.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "error": "Please enter a friend code."}

	# Optional convenience fallback: allow direct IPv4:port input (e.g. 192.168.1.5:24565)
	if trimmed.contains("."):
		return _decode_direct_address(trimmed)

	var cleaned := trimmed.to_upper().replace("-", "").replace(" ", "").replace("_", "")
	if cleaned.length() != CODE_LENGTH:
		return {"ok": false, "error": "Friend code must be 12 characters (XXXX-XXXX-XXXX)."}

	var bits: int = 0
	for i in range(CODE_LENGTH):
		var ch := cleaned.substr(i, 1)
		var idx := ALPHABET.find(ch)
		if idx == -1:
			return {"ok": false, "error": "Invalid character '%s' in friend code." % ch}
		bits = (bits << 5) | idx

	var checksum := bits & 0x0F
	bits = bits >> 4

	var enc: Array[int] = [0, 0, 0, 0, 0, 0]
	for i in range(5, -1, -1):
		enc[i] = bits & 0xFF
		bits = bits >> 8

	var p := bits & 0xFF

	var payload: Array[int] = []
	for i in range(6):
		payload.append(enc[i] ^ _mask_byte(p, i))

	if _compute_checksum(payload, p) != checksum:
		return {"ok": false, "error": "Invalid friend code. Double-check for typos."}

	var port := (payload[4] << 8) | payload[5]
	if port < 1 or port > 65535:
		return {"ok": false, "error": "Invalid port encoded in friend code."}

	var ip := "%d.%d.%d.%d" % [payload[0], payload[1], payload[2], payload[3]]
	return {
		"ok": true,
		"ip": ip,
		"port": port,
		"pin": p,
	}


static func format_input(raw_text: String) -> String:
	var cleaned := ""
	var upper := raw_text.to_upper()
	for i in range(upper.length()):
		var ch := upper.substr(i, 1)
		if ALPHABET.find(ch) != -1:
			cleaned += ch
			if cleaned.length() >= CODE_LENGTH:
				break
	if cleaned.length() <= 4:
		return cleaned
	if cleaned.length() <= 8:
		return "%s-%s" % [cleaned.substr(0, 4), cleaned.substr(4)]
	return "%s-%s-%s" % [cleaned.substr(0, 4), cleaned.substr(4, 4), cleaned.substr(8)]


## Returns local IPv4 candidates ordered from most likely LAN address to localhost.
## Each entry is {"ip": String, "label": String}.
static func get_host_ip_candidates() -> Array[Dictionary]:
	var seen: Dictionary = {}
	var ranked: Array[Dictionary] = []

	for addr in IP.get_local_addresses():
		if seen.has(addr):
			continue
		var octets := _parse_ipv4(addr)
		if octets.is_empty():
			continue
		if addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		seen[addr] = true
		var priority := _classify_ipv4_priority(octets)
		var tag := _classify_ipv4_tag(octets)
		ranked.append({
			"ip": addr,
			"label": "%s (%s)" % [addr, tag],
			"priority": priority,
		})

	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) < int(b["priority"])
	)

	var result: Array[Dictionary] = []
	for item in ranked:
		result.append({
			"ip": item["ip"],
			"label": item["label"],
		})

	result.append({
		"ip": "127.0.0.1",
		"label": "127.0.0.1 (This PC / Local Test)",
	})
	return result


static func _decode_direct_address(text: String) -> Dictionary:
	var ip := text
	var port := DEFAULT_PORT
	if text.contains(":"):
		var parts := text.split(":")
		if parts.size() != 2 or not parts[1].is_valid_int():
			return {"ok": false, "error": "Invalid address format. Use a friend code or IP:port."}
		ip = parts[0].strip_edges()
		port = int(parts[1])
		if port < 1 or port > 65535:
			return {"ok": false, "error": "Port must be between 1 and 65535."}

	if _parse_ipv4(ip).is_empty():
		return {"ok": false, "error": "Invalid IPv4 address."}

	return {
		"ok": true,
		"ip": ip,
		"port": port,
		"pin": -1,
	}


static func _parse_ipv4(ip: String) -> Array[int]:
	var parts := ip.split(".")
	if parts.size() != 4:
		return []
	var octets: Array[int] = []
	for part in parts:
		if part.is_empty() or not part.is_valid_int():
			return []
		var val := int(part)
		if val < 0 or val > 255:
			return []
		octets.append(val)
	return octets


static func _mask_byte(pin: int, index: int) -> int:
	return ((pin * 73) + (37 * (index + 1)) + 0x5A) & 0xFF


static func _compute_checksum(payload: Array[int], pin: int) -> int:
	var acc := (pin * 13 + 7) & 0xFF
	for i in range(payload.size()):
		acc = ((acc * 31) + payload[i] + (i * 17)) & 0xFF
	return ((acc >> 4) ^ acc) & 0x0F


static func _classify_ipv4_priority(octets: Array[int]) -> int:
	var a := octets[0]
	var b := octets[1]
	var c := octets[2]
	# Common home/office LAN ranges first, deprioritizing VirtualBox host-only 192.168.56.x
	if a == 192 and b == 168:
		return 3 if c == 56 else 0
	if a == 10:
		return 1
	if a == 172 and b >= 16 and b <= 31:
		return 2
	# Tailscale / CGNAT VPN range
	if a == 100 and b >= 64 and b <= 127:
		return 2
	return 4


static func _classify_ipv4_tag(octets: Array[int]) -> String:
	var a := octets[0]
	var b := octets[1]
	if a == 192 and b == 168:
		return "LAN"
	if a == 10:
		return "LAN"
	if a == 172 and b >= 16 and b <= 31:
		return "Local / Virtual Network"
	if a == 100 and b >= 64 and b <= 127:
		return "VPN / Tailscale"
	return "Network"
