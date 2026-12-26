# blog-api

A JSON REST service: public reads, authenticated writes, a route group and an in-memory store, with the web framework
[xl-web](https://github.com/hasirciogluhq/xl-web). In this directory:

```
xl pkg install
xl build -o blog-api main.xl
./blog-api s3cret 8080                       # serve on 127.0.0.1:8080
TOKEN=$(./blog-api s3cret token alice)       # a bearer token signed with s3cret (HS256)
curl -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"title":"Hello","body":"First"}' http://127.0.0.1:8080/api/posts
curl http://127.0.0.1:8080/posts
```

Routes: `GET /posts`, `GET /posts/:id` (public); `POST /api/posts`, `PUT /api/posts/:id`, `DELETE /api/posts/:id` (token
required, from the `Authorization` header). A title has 1 to 120 bytes and a body at most 480. The store holds 64 posts.
Errors are answered as problem details (RFC 9457).
