# archive-tool

Compresses and decompresses files with DEFLATE in its gzip (RFC 1952) and zlib (RFC 1950) wrappers, with the package
[xl-compress](https://github.com/hasirciogluhq/xl-compress). In this directory:

```
xl pkg install
xl build -o archive-tool main.xl
./archive-tool gzip notes.txt notes.txt.gz
./archive-tool gunzip notes.txt.gz notes.out
./archive-tool zlib notes.txt notes.zz
./archive-tool unzlib notes.zz notes.out
```

The writer compresses at level 6. The decoders read every block type, check the CRC-32 or Adler-32 of the wrapper and refuse
a file that inflates to more than 64 MiB.
