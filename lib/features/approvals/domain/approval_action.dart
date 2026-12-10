enum ApprovalAction {
  approve,
  defer,
  reject;

  String toJson() => name;
}
