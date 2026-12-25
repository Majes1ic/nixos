# Sends the open items of a Markdown to-do memo to ntfy every morning. Due dates
# are written as `📅 YYYY-MM-DD` in the item.
{
  config,
  pkgs,
  username,
  ...
}:
let
  todo-reminder = pkgs.writeShellApplication {
    name = "todo-reminder";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      # Tokens go through file descriptors to keep them out of the process list
      memo=$(curl -sSf --max-time 30 \
        -H @<(printf 'Authorization: Bearer %s\n' "$MEMOS_TOKEN") \
        "$MEMOS_URL/api/v1/$MEMO_NAME")

      payload=$(jq --arg today "$(date +%F)" '
        def day: strptime("%Y-%m-%d") | mktime / 86400;
        def short: if length > 100 then .[:99] + "…" else . end;
        def when:
          if . < -1 then "\(-.) days overdue"
          elif . == -1 then "1 day overdue"
          elif . == 0 then "today"
          elif . == 1 then "tomorrow"
          else "in \(.) days" end;

        [ .content | split("\n")[]
          | capture("^\\s*[-*] \\[ \\] (?<text>.+)$").text
          | (capture("📅\\s*(?<d>\\d{4}-\\d{2}-\\d{2})").d // null) as $due
          | {
              text: (sub("\\s*📅\\s*\\d{4}-\\d{2}-\\d{2}"; "") | short),
              left: (if $due then ($due | day) - ($today | day) else null end)
            }
        ] as $open
        | ($open | map(select(.left != null)) | sort_by(.left)) as $dated
        | ($open | map(select(.left == null))) as $undated
        | ($dated | map(select(.left <= 7)) | length) as $soon
        | if ($open | length) == 0 then empty else {
            topic: "todo",
            title: ("To-do: \($open | length) open"
              + if $soon > 0 then ", \($soon) due within a week" else "" end),
            priority: (if ($dated | any(.left <= 1)) then 4 else 3 end),
            message: ([
              ($dated | map("• \(.text) (\(.left | when))") | join("\n")),
              ($undated | map("• \(.text)") | join("\n"))
            ] | map(select(. != "")) | join("\n\n"))
          } end
      ' <<<"$memo")

      if [ -z "$payload" ]; then
        echo "No open items"
        exit 0
      fi

      curl -sSf --max-time 30 -o /dev/null \
        -H @<(printf 'Authorization: Bearer %s\n' "$NTFY_TOKEN") \
        --data-binary @- "$NTFY_URL" <<<"$payload"
      echo "Reminder sent"
    '';
  };
in
{
  # MEMOS_TOKEN, MEMO_NAME (memos/<id>) and NTFY_TOKEN
  age.secrets.todoReminderVars.file = ../../secrets/todoReminderVars.age;

  systemd.services.todo-reminder = {
    description = "Send open to-do items to ntfy";
    after = [
      "memos.service"
      "ntfy-sh.service"
    ];
    startAt = "09:00";
    startLimitIntervalSec = 3600;
    startLimitBurst = 5;
    environment = {
      MEMOS_URL = "http://127.0.0.1:5230";
      NTFY_URL = "http://127.0.0.1:2586";
    };
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${todo-reminder}/bin/todo-reminder";
      EnvironmentFile = config.age.secrets.todoReminderVars.path;
      DynamicUser = true;
      Restart = "on-failure";
      RestartSec = "5min";
    };
  };
  # Send a missed reminder after boot
  systemd.timers.todo-reminder.timerConfig.Persistent = true;

  # Lets me resend the reminder after changing the list, without sudo:
  # systemctl start todo-reminder
  security.polkit.enable = true;
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.systemd1.manage-units" &&
          action.lookup("unit") == "todo-reminder.service" &&
          action.lookup("verb") == "start" &&
          subject.user == "${username}") {
        return polkit.Result.YES;
      }
    });
  '';
}
