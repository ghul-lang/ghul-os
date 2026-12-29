# the proxy

The proxy is a Linux program that forwards requests from ghul-os to HTTP and HTTPS services, and streams the responses back. ghul-os doesn't have TCP or
TLS, so it sends the requests to the proxy over UDP. The proxy uses libcurl to connect to the services.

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

# a service that needs an API key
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
| `idle-timeout <seconds>` | sets the idle timeout for the service above it. The default is 900 |
| `record <directory>` | records the requests and replies of the service above it in files. [Recordings](#recordings) has the details |

### the coding agent's model

These settings are for the service that [the coding agent](../README.md#the-coding-agent) uses. All of them except `agent` are for the service above them.

| setting | what it does |
|---|---|
| `agent <name>` | sets which service the agent uses if you don't name one in the call, as in `agent("examples/clock", "claude")`. The default is `gemma` |
| `model <name>` | sets the model's name, if the service has several |
| `accepts-images yes` | makes the agent send pictures to the model |
| `thinking <number>` | sets the model's thinking budget for each response, in tokens. The default is 800 |
| `thinking adaptive` | lets the model decide how much it thinks. The newest Claude models reject a budget |
| `max-output <number>` | sets the most tokens that a response can have, including its thinking. The default is 16000 |
| `effort <level>` | sets the effort, such as `medium` |
| `cache-prompt yes` | makes the agent ask the service to cache the prompt, so that the next request costs less |

For example, these are the settings for a Claude model:

```
agent claude

service claude https://api.anthropic.com/v1/messages
  header anthropic-version: 2023-06-01
  secret x-api-key: /home/me/.config/ghul-os-proxy/claude.key
  model claude-opus-5-6
  thinking adaptive
  max-output 32000
  effort medium
  cache-prompt yes
  accepts-images yes
```

The agent gets these settings from the proxy's service `agent-settings` when it starts. After you change them, restart the proxy and open a new agent. The proxy doesn't send it
the service's URL or headers.

## recordings

You can record what a service gets and sends back, for example to see how the coding agent worked with a model. Add `record` to the service, with a full path:

```
  record /home/me/ghul-os-recordings
```

The proxy then writes three files for each request. The file names start with the request's UTC time:

| file | what is in it |
|---|---|
| `.request.json` | the body of the request |
| `.reply` | the body of the reply, as far as it arrived |
| `.about.json` | the service, the time, the HTTP status, how many milliseconds it took, and `whole`, `stopped` or `failed` |

A stopped reply is one that the program on ghul-os canceled. The coding agent does that when it receives the end of the model's message.

**The recordings have everything that the agent sends, such as your source code.** The proxy creates them so that only you can read them. They don't have
the request's headers, so your API keys aren't in them. Each request of the agent has the whole conversation, and the proxy doesn't delete old
recordings.

`ghul-os-transcripts` turns the agent's recordings into one Markdown file for each session, with its prompts, replies, tool calls, pictures and tokens:

```sh
proxy/transcripts/build.sh
out/proxy/ghul-os-transcripts /home/me/ghul-os-recordings transcripts
```

## what it protects

- **The API keys stay on the computer that runs the proxy.** The proxy doesn't send them to ghul-os, and doesn't print them.
- **A request can only go to a URL in the settings.** It has the name of a service, not a URL or headers, and the proxy doesn't follow redirects.
- **The proxy prints a line when each request starts and ends,** with the service, the size and the status. It doesn't print what is in a request or a reply. It only writes that to files if you
  use `record`.

**The packets between ghul-os and the proxy aren't encrypted or authenticated.** Anyone who can read your local network's traffic can read the requests and replies.
Anyone who can send packets from an allowed address can use your services, which can cost you money. In QEMU, the packets don't leave your
computer.
