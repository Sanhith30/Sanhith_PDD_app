import 'dart:math';

String suggestPassword() {
  final random = Random.secure();
  const groups = [
    'ABCDEFGHJKLMNPQRSTUVWXYZ',
    'abcdefghijkmnopqrstuvwxyz',
    '23456789',
    r'!@#$%*+-?',
  ];
  String choose(String alphabet) => alphabet[random.nextInt(alphabet.length)];
  final alphabet = groups.join();
  final characters = [
    for (final group in groups) choose(group),
    for (int i = 0; i < 16; i++) choose(alphabet),
  ]..shuffle(random);
  return characters.join();
}
