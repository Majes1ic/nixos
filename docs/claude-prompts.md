# Scheduled Claude prompts

Runs prompts through Claude Code on `homelab` on a timer and sends the answers
to a phone through ntfy. Everything lives in
`modules/services/claude-prompts.nix`.

```
claude-prompt-<name>.timer
        │ startAt
        ▼
claude-prompt-<name>.service  (runs as tom)
        │ claude -p, prompt on stdin, only the listed tools
        ▼
answer, or a "failed" message ──► ntfy topic "claude" ──► phone
```

| Prompt | When | What it does |
|---|---|---|
| `nixos-updates` | Sat 10:00 | Security fixes, breaking changes and new releases for the software on homelab |

A run that was missed because the machine was off happens after the next boot.

## How it was built

1. **Claude Code on homelab.** `home/homelab.nix` imports
   `home/programs/claude-code.nix`, the same module the desktops use. Running
   `claude` once on homelab and logging in stores the login in `~/.claude`.
2. **Check that it runs unattended.** `claude -p "..."` over SSH answers and
   exits without a terminal, so a systemd service can run it.
3. **The runner.** A small script passes the prompt to `claude -p` and posts the
   answer to ntfy. If Claude fails or says nothing, it sends a high-priority
   "failed" message instead.
4. **The option.** `custom.services.claude-prompts.<name>` creates one service
   and one timer per prompt.
5. **ntfy access.** The existing `todo-reminder` ntfy user may also write to the
   `claude` topic, so no new secret was needed. It can't read any topic.
6. **Testing.** The runner was run on another machine against a fake ntfy
   server, once normally and once logged out to check the failure message.

### Why it works this way

- **systemd timers, not Claude's own scheduler.** Prompts scheduled inside a
  Claude session are lost when that session closes. Timers survive reboots.
- **Few tools.** Nobody is there to approve anything, so a prompt only gets the
  tools in its `tools` list, and no MCP servers. The default is web search and
  web pages: no shell and no files. Web pages can contain hostile instructions,
  so think twice before giving one prompt both web access and `Bash` or `Read`.
- **Tokens stay out of reach.** The ntfy and Memos tokens are removed from
  Claude's environment. The runner sends the notification itself.
- **`ProtectSystem = "full"`, not `"strict"`.** Strict makes the home directory
  read-only, and Claude has to write there to renew its login.
- **Answers are cut at 3900 bytes**, because ntfy messages are limited to 4096.
  Ask for a short plain-text answer in the prompt.

## Setting it up

1. Import `modules/services/claude-prompts.nix` in `hosts/homelab/default.nix`
   and switch.
2. Run `claude` on homelab once and log in.
3. In the ntfy app, subscribe to the topic `claude` on the self-hosted server.
4. Send a test: `sudo systemctl start claude-prompt-nixos-updates`. It takes a
   few minutes.

## Adding a prompt

```nix
custom.services.claude-prompts.example = {
  title = "Example";       # notification title, ASCII only
  startAt = "Mon 08:45";   # systemd calendar expression
  prompt = ''
    What to do, and how to format the answer for a phone notification.
  '';
};
```

- **This repo is public, and so is `prompt`.** For a private prompt, set
  `promptFile = "/path/on/homelab.md";` instead. `tom` must be able to read it.
- For a single run, give a full date: `startAt = "2027-01-15 08:45"`. Remove the
  prompt afterwards.
- Check a time with `systemd-analyze calendar "Mon 08:45"`.
- To allow other tools, set `tools`, for example `[ "WebSearch" ]`.
- Runs count towards the Claude plan's usage limits.

## Checking and fixing

```
systemctl list-timers 'claude-prompt-*'            # next and last run
sudo systemctl start claude-prompt-<name>          # run now
journalctl -u claude-prompt-<name>                 # errors
claude auth status                                 # login and its expiry date
```

| Problem | Likely cause |
|---|---|
| "failed" notification, `Not logged in` in the journal | The login expired. Run `claude auth login` on homelab as `tom`. |
| "Answer sent" in the journal, nothing on the phone | The phone isn't subscribed to `claude`, or can't reach ntfy (it needs the LAN or the VPN). |
| No notification and the service failed | ntfy was down or refused the message. See the journal. |
| The answer stops mid-sentence | It was over 3900 bytes. Ask for a shorter one. |

### The login expires

The normal login lasts a few weeks, and `claude auth status` shows
`loginExpiresAt`. Until it is replaced, log in again before that date.

`claude setup-token` makes a longer-lasting token for unattended use. It would go
in as `CLAUDE_CODE_OAUTH_TOKEN=...` in an agenix env file that the service
loads. This isn't set up or tested yet.

## Turning it off

Remove a prompt's definition to stop that one, or remove the import from
`hosts/homelab/default.nix` to stop them all, then switch.
