# the proxy

The proxy is a Linux program that passes requests from ghul-os on to HTTP services, and sends the replies back as they arrive. ghul-os doesn't have TCP or
encryption, so it sends the requests to the proxy over UDP. The proxy uses libcurl to connect to the services.

```sh
proxy/build.sh
out/proxy/ghul-os-proxy settings.txt
```

If you leave out the file, the proxy listens on 127.0.0.1:4680, where ghul-os can reach it from QEMU. It then only has the service `echo`, which slowly sends back what it receives.

## settings

This example has two services. Each request is a `POST` with a JSON body.

```
# a model on this computer
service local http://127.0.0.1:8080/v1/chat/completions

# a service that needs a key
service hosted https://api.example.com/v1/messages
  header version: 2026-01-01
  secret x-api-key: /home/me/.config/ghul-os-proxy/hosted.key
```

| setting | what it does |
|---|---|
| `listen <address>:<port>` | sets where the proxy listens. The default is `127.0.0.1:4680` |
| `allow <address>` | adds a computer that the proxy answers. If you don't add any, that is only 127.0.0.1 |
| `service <name> <url>` | adds a service |
| `header <name>: <value>` | adds a header to each request to the service above it |
| `secret <name>: <file>` | does the same, but the value is in a file. The proxy refuses to start if other users can read the file |
| `silence <seconds>` | sets how long the service above it can be silent before the request fails. The default is 900 |

## what it protects

- **The keys stay on the computer that runs the proxy.** The proxy doesn't send them to ghul-os, and doesn't print them.
- **A request can only go to a URL in the settings.** It has the name of a service, not a URL or headers, and the proxy doesn't follow redirects.
- **The proxy prints a line when each request starts and ends,** with the service, the size and the status. It doesn't print what is in a request or a reply.

**The packets between ghul-os and the proxy aren't encrypted or signed.** Anyone who can read your local network's traffic can read the requests and replies.
Anyone who can send packets from an allowed address can use your services, which can cost you money. In QEMU, the packets don't leave your
computer.
