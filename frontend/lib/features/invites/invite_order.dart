int comparePlayInviteStatuses(Object? first, Object? second) {
  int priority(Object? status) => switch (status) {
    'ACCEPTED' => 0,
    'PENDING' => 1,
    'REJECTED' => 2,
    _ => 3,
  };
  return priority(first).compareTo(priority(second));
}
