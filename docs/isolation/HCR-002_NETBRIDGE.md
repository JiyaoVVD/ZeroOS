# VM Hardware Change Request (HCR)

- **HCR ID**: HCR-002
- **Title**: Hardware DNS Resolver & Async HTTPS/TLS Client Bridge (MERIDIAN NetBridge)
- **Category**: [ ] New ISA Opcode  |  [x] New MMIO Device  |  [ ] VM Limit / Host Backend

## 1. Why Guest-Only Software Cannot Solve This
ZeroOS currently only has an outbound IPv4 TCP client (`0x003F0180..0x003F0194`) that requires raw IPv4 addresses and has no DNS resolver or TLS 1.2/1.3 cipher/certificate stack. Guest code cannot resolve domain names via the host OS resolver (`getaddrinfo`) or establish modern HTTPS/TLS connections with OS root CA verification without a host-bridged MMIO peripheral in `vm/zsvm.c`.

## 2. Proposed Hardware Interface
Assigned cleanly in FREE MMIO space (`0x003F0210 .. 0x003F0244`, right after HCR-001 RTC `0x003F0200..0x003F0208`):

### A. Hardware DNS Resolver (`0x003F0210 .. 0x003F021C`)
- `0x003F0210` (`MMIO_DNS_HOST_ADDR`, **R/W**): Guest physical RAM address of NUL-terminated hostname string (e.g. `"example.com"`).
- `0x003F0214` (`MMIO_DNS_CMD`, **W**): Write `1` to start DNS IPv4 lookup (`0` to reset to Idle).
- `0x003F0218` (`MMIO_DNS_STATUS`, **R**): `0`=Idle, `1`=Busy, `2`=Done, `3`=Error.
- `0x003F021C` (`MMIO_DNS_RESULT_IP`, **R**): Resolved IPv4 packed big-endian `(a<<24)|(b<<16)|(c<<8)|d` (or `0` on error).

### B. Hardware Async HTTPS/TLS Client (`0x003F0220 .. 0x003F0244`)
- `0x003F0220` (`MMIO_HTTP_URL_ADDR`, **R/W**): Guest physical RAM address of NUL-terminated URL (`"https://..."` or `"http://..."`).
- `0x003F0224` (`MMIO_HTTP_BODY_ADDR`, **R/W**): Guest physical RAM address of optional POST body (`0` for GET).
- `0x003F0228` (`MMIO_HTTP_BODY_LEN`, **R/W**): Byte length of POST body (`0` for GET).
- `0x003F022C` (`MMIO_HTTP_HDR_ADDR`, **R/W**): Guest physical RAM address of optional NUL-terminated extra headers (e.g. `"Authorization: Bearer ...\r\n"`, or `0`).
- `0x003F0230` (`MMIO_HTTP_RESP_ADDR`, **R/W**): Guest physical RAM address of response destination buffer.
- `0x003F0234` (`MMIO_HTTP_RESP_CAP`, **R/W**): Max bytes writable to `MMIO_HTTP_RESP_ADDR`.
- `0x003F0238` (`MMIO_HTTP_CMD`, **W**): Write `1`=Async `GET`, `2`=Async `POST`, `0`=Reset to Idle.
- `0x003F023C` (`MMIO_HTTP_STATUS`, **R**): `0`=Idle, `1`=Busy, `2`=Done, `3`=Error.
- `0x003F0240` (`MMIO_HTTP_CODE`, **R**): HTTP numeric status code (e.g. `200`, `404`, or `0` on transport error).
- `0x003F0244` (`MMIO_HTTP_RESP_LEN`, **R**): Actual bytes written to `MMIO_HTTP_RESP_ADDR` (`<= RESP_CAP`).

### Thread-Safety / Async Behavior
- **Non-blocking**: Writing `MMIO_DNS_CMD = 1` or `MMIO_HTTP_CMD = 1/2` immediately sets `STATUS = 1 (Busy)` and spawns a detached background worker thread (Windows `CreateThread` using Winsock2 `getaddrinfo` / `WinHTTP` with `WINHTTP_FLAG_SECURE` for `https://`).
- On completion, the worker copies the response payload into Guest RAM (bounds-checked against `RAM_SIZE` and `RESP_CAP`), updates `RESULT_IP` / `HTTP_CODE` / `RESP_LEN`, and atomically publishes `STATUS = 2 (Done)` or `3 (Error)`. Core 0 never blocks!

## 3. Host C Implementation Contract (`vm/zsvm.c`)
```c
// State registers (atomic status for lock-free Core 0 polling):
static uint32_t mmio_dns_host_addr = 0, mmio_dns_ip = 0;
static volatile int mmio_dns_status = 0; // 0=idle,1=busy,2=done,3=err

static uint32_t mmio_http_url_addr = 0, mmio_http_body_addr = 0, mmio_http_body_len = 0;
static uint32_t mmio_http_hdr_addr = 0, mmio_http_resp_addr = 0, mmio_http_resp_cap = 0;
static uint32_t mmio_http_code = 0, mmio_http_resp_len = 0;
static volatile int mmio_http_status = 0; // 0=idle,1=busy,2=done,3=err

// DNS worker: getaddrinfo(host, NULL, &hints_AF_INET, &res) ->
//   uint8_t *b = (uint8_t*)&((struct sockaddr_in*)res->ai_addr)->sin_addr;
//   mmio_dns_ip = ((uint32_t)b[0]<<24)|((uint32_t)b[1]<<16)|((uint32_t)b[2]<<8)|b[3];
//   mmio_dns_status = 2;

// HTTP worker (Windows WinHTTP):
//   WinHttpCrackUrl -> WinHttpOpen -> WinHttpConnect -> WinHttpOpenRequest(L"GET"/L"POST", WINHTTP_FLAG_SECURE if https)
//   -> optional WinHttpAddRequestHeaders -> WinHttpSendRequest -> WinHttpReceiveResponse
//   -> WinHttpQueryHeaders(WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER) -> mmio_http_code
//   -> loop WinHttpReadData into Guest RAM[mmio_http_resp_addr .. +cap] -> mmio_http_resp_len
//   -> mmio_http_status = 2; (on failure: mmio_http_status = 3)
```

## 4. Guest Verification Test
- Test path inside ZeroFS: `/src/tests/test_hcr_002.z` (pre-compiled binary: `/home/test_hcr_002.rom`)
- Expected PASS output: `HCR-002 DNS + HTTPS HARDWARE TEST PASS!`
