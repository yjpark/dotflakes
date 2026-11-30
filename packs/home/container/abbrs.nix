{
  programs.fish.shellAbbrs = {
    c = "claude-deepseek --dangerously-skip-permissions";
    cs = "claude-deepseek --dangerously-skip-permissions --model sonnet";
    co = "claude-deepseek --dangerously-skip-permissions --model opus";
    ch = "claude-deepseek --dangerously-skip-permissions --model haiku";
    cn = "claude-deepseek --dangerously-skip-permissions --model opusplan";
    ck = "claude-kimi --dangerously-skip-permissions";
    cks = "claude-kimi --dangerously-skip-permissions --model sonnet";
    cko = "claude-kimi --dangerously-skip-permissions --model opus";
    ckh = "claude-kimi --dangerously-skip-permissions --model haiku";
    ckn = "claude-kimi --dangerously-skip-permissions --model opusplan";
    x = "codex --dangerously-bypass-approvals-and-sandbox";
    k = "kimi --yolo";
  };
}
