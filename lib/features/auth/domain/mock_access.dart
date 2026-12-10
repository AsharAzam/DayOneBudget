/// Seed values used only to build digests and to show the mock demo.
/// Account records keep the digest, not these strings.
abstract final class MockAccess {
  static const demoEmail = 'amina@northhouse.app';
  static const demoPassword = 'Family#2026';
  static const inviteCode = 'NORTH7';
  static const householdId = 'household-demo';
  static const aminaPin = '2580';
  static const omarPin = '1470';
  static const hiraPin = '3690';
  static const zaynPin = '8021';

  static String pinFor(String memberId) => switch (memberId) {
        'amina' => aminaPin,
        'omar' => omarPin,
        'hira' => hiraPin,
        'zayn' => zaynPin,
        _ => '',
      };
}
