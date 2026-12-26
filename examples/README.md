# Examples

Complete programs. Each directory holds a `main.xl`, and most a README: what it does, how to build and run it.
The short programs that the documentation shows are in `xlang-docs/examples/` (see the Examples page of the documentation site).

Build one in its directory, for example (`xl pkg install` only where there is an `xlang.toml`):

```
cd examples/blog-api
xl pkg install
xl build -o blog-api main.xl
./blog-api s3cret 8080
```

CI type-checks all of them.

| Program | Needs |
|---|---|
| `blog-api/` | a package (xl-web); serves on 127.0.0.1 |
| `https-server/` | a PEM certificate and key; a package (xl-web) |
| `certificate-inspect/` | a PEM certificate (optional root and CRL) |
| `jwt-tool/` | a secret, or a JSON Web Key |
| `archive-tool/` | an input file; a package (`xl pkg install` in its directory) |
| `dns-lookup/` | a host name and a resolver (the system's) |
| `payment/` | nothing; an interface with one implementing class |
