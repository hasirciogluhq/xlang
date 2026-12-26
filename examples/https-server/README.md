# https-server

An HTTPS server on all interfaces with routes for a greeting, a path parameter, and the Unix time as JSON, with the web
framework [xl-web](https://github.com/hasirciogluhq/xl-web). In this directory:

```
xl pkg install
xl build -o https-server main.xl
./https-server server.crt server.key 8443
curl --cacert ca.crt https://localhost:8443/time
```

The certificate and key are PEM files. A file that is missing or unreadable stops the program with exit status 1. The port
defaults to 8443. It serves HTTP/2 to a client that asks for it and HTTP/1.1 otherwise; Ctrl+C stops it.
