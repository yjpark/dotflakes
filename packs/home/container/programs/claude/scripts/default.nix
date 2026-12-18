{ flake, ... }: {
  home.file = {
    ".claude/scripts/case-context.py".source = flake.inputs.kudo + "/scripts/case-context.py";
    ".claude/scripts/case_backend.py".source = flake.inputs.kudo + "/scripts/case_backend.py";
    ".claude/scripts/pickup-list.py".source = flake.inputs.kudo + "/scripts/pickup-list.py";
  };
}
