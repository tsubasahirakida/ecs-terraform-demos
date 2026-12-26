FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
ARG GIT_SHA=unknown
RUN CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.gitSHA=${GIT_SHA}" -o /app .

# シェルと wget があるイメージにする。
# タスク定義のヘルスチェックと ECS Exec で使う。
FROM alpine:3
RUN adduser -D -u 10001 app
USER app
COPY --from=build /app /app
EXPOSE 8080
ENTRYPOINT ["/app"]
