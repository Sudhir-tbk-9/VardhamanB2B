# Invoice PDFs: the 8081 problem and the `/invoice-pdf/` proxy

Done on 2026-12-17, on the client's server (`b2b.amefird.in`, Apache 2.4 on
Ubuntu) and in the portal (branch `deploy/uat-7`). On 2026-12-28 the proxy,
found reverted, was put back, and the fixed 8081 script was installed
(section 8); the portal side is on `deploy/uat-7.1`. This page records what
was wrong, what was changed, how, and where, so it can be checked, repeated
or undone.

## 1. Summary

| | Before | After |
|---|---|---|
| Portal asks for a PDF at | `https://b2b.amefird.in:8081/download/CAMSInvoicing/<file>` | `https://b2b.amefird.in/invoice-pdf/<file>` |
| Certificate the browser sees | self-signed `CN=AUSM` (refused) | the site's Sectigo certificate (trusted) |
| Port the user needs | 8081 (often closed, VPN only) | 443 (the normal site) |
| PDF button in Open / Paid | commented out | on, opens the PDF in a viewer with Download |

PD (`/`), PY (`/vytldev/`), `/vytlold/` and PD's existing
`download/CAMSInvoicing` folder are served exactly as before.

## 2. The issue

The Open and Paid lists have a PDF button per invoice. It had been commented
out since the first commit; turned back on, every click said
"Invoice not found". The browser console showed
`GET https://b2b.amefird.in:8081/download/CAMSInvoicing/<invoiceNo>_<docType>.pdf`
failing with `ERR_CONNECTION_TIMED_OUT` (off VPN) or `ERR_CONNECTION_RESET`
(on VPN).

The PDFs come from a small Python service on the same server: the FTP-HTTPS
proxy on port 8081 (`scripts/ftp_http_server.py`, systemd unit
`python_ftp_https_proxy.service`). It fetches the file from the FTP server and
returns it, behind Basic auth.

What was found, in order:

1. **Self-signed certificate on 8081.** Port 8081 presents a certificate
   issued by AUSM to itself (`CN=AUSM`, Pune), not by a trusted authority.
   Browsers refuse it silently for requests made by a page; the portal then
   shows its general "Invoice not found". Port 443 uses a proper Sectigo
   certificate for `b2b.amefird.in`.
2. **No CORS on 8081.** The service sends no CORS headers and does not answer
   the browser's preflight (`OPTIONS`). So even with a trusted certificate, a
   page on `https://b2b.amefird.in` (port 443) could not read a reply from
   port 8081, which is a different origin.
3. **Port 8081 reachability.** From outside the client VPN the port timed
   out.
4. **The 8081 service was frozen.** On the server, `curl` to
   `https://127.0.0.1:8081` got no answer. `ss` showed the listen queue full
   (`LISTEN 6 5`), the service busy writing a reply (2,237 bytes unsent) to
   one client that had stopped reading, and two more connections never
   accepted. The script serves one request at a time with no timeout, so one
   stuck client freezes it for everyone.

Getting a trusted certificate for 8081 is the client's (VYTL's) side, not
ours, so we did not change certificates. Instead the PDFs are served through
the main site on 443.

## 3. What we did

### 3.1 On the server

**a. Restarted the frozen 8081 service** (only this service):

```bash
sudo systemctl restart python_ftp_https_proxy.service
```

Afterwards `curl -sk https://127.0.0.1:8081/download/CAMSInvoicing/x.pdf`
answered `401` (up, asks for login). Its unit already restarts it every 8
hours (`RuntimeMaxSec=28800`), so a restart is routine for it.

**b. Checked before changing anything** (read-only):

- The 443 site is `/etc/apache2/sites-enabled/b2b.amefird.in.conf`, a link to
  **`/etc/apache2/sites-available/b2b.amefird.in.conf`**; its
  `<VirtualHost *:443>` block starts at line 32 (PD `DocumentRoot`,
  `Alias /vytldev`, `Alias /vytlold`, SSL lines, logs).
- No `ProxyPass`, `SSLProxy` or `RewriteRule` existed in
  `sites-enabled/` or `conf-enabled/`.
- Modules: `ssl` and `rewrite` loaded; `proxy` and `proxy_http` not.
- **PD's web root has a real `download/CAMSInvoicing` folder**
  (`/var/www/b2b.amefird.in/public_html/vytlprod/build/web/download/CAMSInvoicing`,
  one file, July 2025). A proxy on `/download/CAMSInvoicing/` would have
  hidden it, so a new path was chosen: **`/invoice-pdf/`**, which exists in
  none of the web roots (PD, PY, vytlold).
- The line `SSLCertificateKeyFile /etc/ssl/certs/b2b.amefird.in.key` occurs
  once, inside the 443 block: the new lines go right after it.

**c. Backed up the site file, added the proxy, reloaded Apache:**

```bash
CONF=$(readlink -f /etc/apache2/sites-enabled/b2b.amefird.in.conf)
sudo cp -a "$CONF" "$CONF.bak_$(date +%F)"      # backup: b2b.amefird.in.conf.bak_2026-12-17

cat > /tmp/pdfproxy.conf <<'EOF'

    # Invoice PDFs for the B2B portal (PD and PY): /invoice-pdf/ is passed on
    # to the FTP-HTTPS proxy on 8081 (self-signed certificate). Only this path.
    SSLProxyEngine On
    SSLProxyVerify none
    SSLProxyCheckPeerCN off
    SSLProxyCheckPeerName off
    SSLProxyCheckPeerExpire off
    ProxyPass        /invoice-pdf/ https://127.0.0.1:8081/download/CAMSInvoicing/ timeout=60
    ProxyPassReverse /invoice-pdf/ https://127.0.0.1:8081/download/CAMSInvoicing/
EOF

sudo sed -i '/SSLCertificateKeyFile \/etc\/ssl\/certs\/b2b.amefird.in.key/r /tmp/pdfproxy.conf' "$CONF"
sudo a2enmod proxy proxy_http
sudo apachectl configtest && sudo systemctl reload apache2
```

What these lines do:

- `ProxyPass` / `ProxyPassReverse`: a request to
  `https://b2b.amefird.in/invoice-pdf/<file>` is passed by Apache to
  `https://127.0.0.1:8081/download/CAMSInvoicing/<file>` inside the server,
  and the reply returned to the browser. Only this path; the service's
  `/list` and other folders are not reachable through 443.
- `SSLProxy*`: Apache's own connection to 8081 accepts its self-signed
  certificate. This is only the hop inside the server; visitors still get the
  Sectigo certificate.
- The browser's `Authorization` (Basic) header is passed on unchanged, so the
  8081 service still checks its login.
- `a2enmod proxy proxy_http` loads the proxy modules. `ProxyRequests` stays
  off, so the server does not become an open proxy for other sites.
- `configtest` first: Apache is reloaded only if the config is valid. A
  reload does not drop PD or PY visitors.

### 3.2 In the portal (branch `deploy/uat-7`)

| File | Change |
|---|---|
| `lib/api/api.dart` | `_fileDio` base URL `https://b2b.amefird.in:8081` → `https://b2b.amefird.in`; download path `/download/CAMSInvoicing/<file>` → `/invoice-pdf/<file>` (`_downloadFile`, `_downloadFileWeb`). A reply counts only if it is a real PDF (starts with `%PDF`, `_isPdf`), so an HTML page is never saved as an invoice. |
| `lib/invoices/invoice_pdf_button.dart` (new) | The PDF button of a row: fetches the PDF; on web opens it in `InvoicePdfDialog`, in the app saves it as before; "Invoice not found" when there is none. Compact, so its loader fits the column. |
| `lib/invoices/invoice_pdf_dialog.dart` (new) | The viewer, up to 1400 px wide, header in the active theme (its colour and background image, as Stock Check): the browser's own PDF viewer in an iframe (blob URL), with the file name, a **Download** button (saves `<invoiceNo>_<docType>.pdf`) and a close button. Not `pdfrx`: its 1.0.101 does not build on Flutter 3.47. |
| `lib/open/open_invoices_list.dart` | New **PDF** column after the checkbox; old commented-out block and its unused imports removed. |
| `lib/paid/paid_invoices_list.dart` | The commented-out Download column brought back as the **PDF** column; other columns share the remaining width. |
| `scripts/ftp_http_server.py` | The 8081 service, fixed so one stuck client no longer freezes it (section 6.2). Installed on the server on 2026-12-28 (section 8); the repo copy has the server's full `CERT_FILE` / `KEY_FILE` paths, so it is the same file as the live one. |

The portal change and the server change belong together: a build with
`/invoice-pdf/` needs the proxy, and the proxy is unused until such a build
is deployed. PD and PY share the host and the 8081 service, so the same
change serves both (cherry-pick the portal commit to PD; no PD/PY switch).

## 4. How it was checked

After the reload, from outside the server:

| URL | Result | Meaning |
|---|---|---|
| `https://b2b.amefird.in/invoice-pdf/x.pdf` | 401 | proxy reaches 8081, which asks for login |
| `https://b2b.amefird.in/` | 200 | PD unchanged |
| `https://b2b.amefird.in/vytldev/` | 200 | PY unchanged |
| `https://b2b.amefird.in/vytlold/` | 200 | unchanged |
| `https://b2b.amefird.in/download/CAMSInvoicing/` | 200 | PD's own folder unchanged |

In the portal (local run), clicking a PDF icon fetched the invoice through
`/invoice-pdf/`.

`curl` to `https://b2b.amefird.in/` from the server itself returns `000`
(for PD as well): the server cannot reach its own public address, which is
how its network is set up, not a fault. Test from a PC instead.

How to read other answers to `/invoice-pdf/x.pdf`:

- `502` / `503`: Apache cannot reach 8081 (service stopped or frozen; see 6).
- `200` with the PD page: the proxy lines are not in the 443 site that
  answers.
- In the portal, "Invoice not found" with `404` in the Network tab: the FTP
  server has no such file.

## 5. How to undo

Server (puts the site file back as it was; the two modules can stay, they do
nothing without `ProxyPass`):

```bash
CONF=/etc/apache2/sites-available/b2b.amefird.in.conf
sudo cp -a "$CONF.bak_2026-12-28_0109" "$CONF"   # was .bak_2026-12-17 before 2026-12-28
sudo apachectl configtest && sudo systemctl reload apache2
```

Portal: revert the commit. A build without it uses port 8081 directly again.

## 6. The 8081 freeze

### 6.1 What happens

The live `ftp_http_server.py` serves one request at a time, with no timeout,
and does the TLS handshake for every new connection inside the main loop
(`accept()`). So one client that connects and then stalls (never finishes the
handshake, or stops reading the reply: a phone losing signal, a closed tab, a
dropped VPN) blocks every other request until that connection dies.

Seen on 2026-12-17:

| Time (IST) | What |
|---|---|
| morning | 8081 frozen: `LISTEN 6 5` (queue full), one reply of 2,237 bytes stuck unsent to a client that stopped reading, two connections never accepted. Fixed by a restart at 11:25. |
| midday | Frozen again. Portal: `GET /invoice-pdf/26000394_E3.pdf` → **503 Service Unavailable** from Apache (it waited its `timeout=60` for 8081). 8081 did not answer even directly. |
| shortly after | Working again without a restart (`/invoice-pdf/x.pdf` → 401 in 0.2 s): the stuck connection had died on its own (TCP gives up on an unresponsive client after some minutes). |

So it is intermittent: fine for hours, then frozen for minutes until the
stuck connection dies or the service is restarted. While frozen, both the
portal (503 / "Invoice not found") and the mobile app (same 8081 service)
get no PDFs. The unit's own restart every 8 hours (`RuntimeMaxSec=28800`) is
too rare to help.

How to recognise it:

- Portal Network tab: `/invoice-pdf/...` → **503** after about a minute.
- On the server: `curl -sk --max-time 15 https://127.0.0.1:8081/download/CAMSInvoicing/x.pdf`
  → no answer (`000`) instead of 401; `sudo ss -tlnp | grep :8081` shows the
  first number (waiting connections) at or above the second (queue size).

Quick relief (only this service, a few seconds down):

```bash
sudo systemctl restart python_ftp_https_proxy.service
```

### 6.2 The fix (installed on 2026-12-28)

`scripts/ftp_http_server.py` in this repo changes
only how connections are handled. Port, logins, FTP folder, certificate and
endpoints are the same.

| Change | Why |
|---|---|
| `ThreadingHTTPServer` instead of `HTTPServer` | One thread per request: a slow or stuck client blocks only itself. |
| `timeout = 30` on the handler (`CLIENT_TIMEOUT`) | A silent connection is closed after 30 s instead of never. |
| `do_handshake_on_connect=False`, handshake in `setup()` | The TLS handshake runs in the request's own thread under that timeout, not in `accept()` of the main loop. |
| `FTP(..., timeout=30)` (`FTP_TIMEOUT`) | A slow FTP server cannot hang a request forever. |
| File kept in memory (`io.BytesIO`), `Content-Length` sent | Parallel requests for the same invoice no longer share one temporary file on disk. |

Tested on a PC (2026-12-17): the old and new script side by side, three
connections held open without a handshake (the freeze):

| | Before stall | During stall |
|---|---|---|
| Old script (live on the server) | 401 | 000, frozen |
| Fixed script | 401 | 401 in 0.04 s |

How it was installed (done on 2026-12-28, see section 8; kept here to
repeat it): upload the original from git, check the live script against it,
back it up, replace, restart.

From Windows PowerShell:

```powershell
cd D:\Vardhamaan\vardhman_b2b
git show bced8f8:scripts/ftp_http_server.py > $env:TEMP\ftp_http_server.orig.py
scp $env:TEMP\ftp_http_server.orig.py scripts\ftp_http_server.py <user>@<server-ip>:/tmp/
```

On the server:

```bash
LIVE=/home/vytl/ausm/scripts/ftp_http_server.py
# /home/vytl is not readable without sudo, and sudo diff cannot read <(...):
# copy the live file to /tmp first.
sudo cat "$LIVE" | tr -d '\r' > /tmp/live.py
tr -d '\r' < /tmp/ftp_http_server.orig.py > /tmp/orig.py
diff /tmp/orig.py /tmp/live.py
# Any difference besides CERT_FILE / KEY_FILE: stop, merge it into the fix.
BAK="$LIVE.bak_$(date +%F_%H%M)"
sudo cp -a "$LIVE" "$BAK"
sudo cp /tmp/ftp_http_server.py "$LIVE"
sudo chown --reference="$BAK" "$LIVE"
sudo chmod --reference="$BAK" "$LIVE"
sudo systemctl restart python_ftp_https_proxy.service
sleep 3
systemctl status python_ftp_https_proxy.service --no-pager | head -5
curl -sk --max-time 15 -o /dev/null -w "8081 local: %{http_code}\n" https://127.0.0.1:8081/download/CAMSInvoicing/x.pdf   # 401
```

Undo: `sudo cp -a "$LIVE.bak_<date>" "$LIVE"` and restart the service.

The service belongs to the client's setup (also used by the mobile app).

## 7. Other open points

- **Logins in the code.** The 8081 Basic auth is built into the portal's code
  (`lib/api/api.dart`), so anyone who opens the web portal can read it, and
  `scripts/ftp_http_server.py` in this repo holds the FTP login in plain
  text. Worth raising with VYTL.
- **Certificate chain on 443.** `openssl s_client` on 443 reports
  `unable to verify the first certificate` (the intermediate is not sent).
  Browsers usually fetch it themselves; some tools do not. Client side, not
  changed here.

## 8. 2026-12-28: proxy put back, freeze fix installed

### 8.1 What was found

- The `/invoice-pdf/` proxy had been reverted: the site file was the
  2026-12-17 backup again (2014 bytes, Jul 2025), no `ProxyPass` /
  `SSLProxy` lines, `proxy` modules not loaded. The 8081 service was up
  (`401`).
- The unit's `RuntimeMaxSec` is now `3600` (was `28800` on 2026-12-17): the
  service is restarted every hour, probably as a workaround for the freeze.
  Left as is. The unit has no `User=` (runs as root),
  `WorkingDirectory=/home/vytl/ausm/scripts`, Python 3.10.12.
- The live `ftp_http_server.py` (4253 bytes, Feb 2025) differed from the
  repo's original (`bced8f8`, 4205 bytes) in two lines only:
  `CERT_FILE` / `KEY_FILE` are full paths
  (`/home/vytl/ausm/scripts/cert.pem`, `.../key.pem`). Checked by hash: the
  original with those two paths gives exactly the live file's SHA-256.

### 8.2 What was done (SSH user `b2bdev`, sudo)

| Step | Command (short) | Backup | Result |
|---|---|---|---|
| Back up the site file | `sudo cp -a "$CONF" "$CONF.bak_$(date +%F_%H%M)"` | `/etc/apache2/sites-available/b2b.amefird.in.conf.bak_2026-12-28_0109` | |
| Proxy lines back in | section 3.1 c (`sed ... r /tmp/pdfproxy.conf`), `a2enmod proxy proxy_http`, `configtest`, `reload` | | lines 61-67 of the site file; `Syntax OK` |
| Fixed script merged | `scripts/ftp_http_server.py` with the server's full cert/key paths, SHA-256 (LF) `55acd87f61997c7c5d07eb7146d814c7c447f6e142e8bd7240d5a0d91af6e6f1` | | |
| Fixed script installed | section 6.2 (`scp` to `/tmp`, check hash, back up, copy, `chown`/`chmod --reference`, restart) | `/home/vytl/ausm/scripts/ftp_http_server.py.bak_2026-12-28_0137` | `active (running)`, `8081 local: 401` |

`AH00558` (no global `ServerName`) during `configtest` is an old warning,
unrelated. The two comment lines of the proxy block were not pasted on the
server; harmless.

### 8.3 Checks

| Check | Result |
|---|---|
| From a PC: `https://b2b.amefird.in/invoice-pdf/x.pdf` | 401 in 0.18 s (proxy reaches 8081) |
| From a PC: `/`, `/vytldev/`, `/download/CAMSInvoicing/` | 200 (unchanged) |
| Freeze test on the server: 3 connections held open without a handshake, then a request | `401 in 0.009s`, service `active` (the old script gave `000`) |

Freeze test:

```bash
for i in 1 2 3; do (exec 3<>/dev/tcp/127.0.0.1/8081; sleep 40) & done
sleep 2
curl -sk --max-time 15 -o /dev/null -w "during stall: %{http_code} in %{time_total}s\n" https://127.0.0.1:8081/download/CAMSInvoicing/x.pdf
wait
```

### 8.4 Undo

```bash
# Proxy
sudo cp -a /etc/apache2/sites-available/b2b.amefird.in.conf.bak_2026-12-28_0109 /etc/apache2/sites-available/b2b.amefird.in.conf
sudo apachectl configtest && sudo systemctl reload apache2
# 8081 script
sudo cp -a /home/vytl/ausm/scripts/ftp_http_server.py.bak_2026-12-28_0137 /home/vytl/ausm/scripts/ftp_http_server.py
sudo systemctl restart python_ftp_https_proxy.service
```

### 8.5 Portal and open points

- PY (`deploy/uat-7.1`): `_fileDio` back to `https://b2b.amefird.in` +
  `/invoice-pdf/<file>`; the "Invoice server not reachable" message kept.
  Needs a new PY build on `/vytldev/` to take effect.
- PD (`deploy/pd-7.1`) still asks `:8081` directly: cherry-pick the PY
  commit before the next PD build.
- Mobile app (same 8081 service): open one real invoice to confirm.
- With the freeze fixed, `RuntimeMaxSec` can go back to `28800` if VYTL
  wants; not needed.
