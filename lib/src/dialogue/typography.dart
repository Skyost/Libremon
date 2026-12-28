/// French typography: non-breaking spaces before `! ? ; : »` and after `«`.
String frenchSpacing(String text) => text.replaceAllMapped(RegExp(r' ([!?;:»])'), (m) => '\u00a0${m[1]}').replaceAll('« ', '«\u00a0');

/// Removes a leading `SPEAKER:` label when it repeats [speaker], ignoring
/// case and accents. Lines that would become empty are kept.
String withoutSpeakerLabel(String text, String speaker) {
  if (speaker.isEmpty) {
    return text;
  }
  String label(String s) => s.toUpperCase().replaceAll(RegExp('[ÉÈÊË]'), 'E').replaceAll(RegExp('[ÀÂÄ]'), 'A').replaceAll('Ç', 'C');
  final String expected = label(speaker);
  return text
      .split('\n')
      .map((line) {
        final int mark = line.indexOf(RegExp('[:：]'));
        if (mark < 1 || label(line.substring(0, mark).trimRight()) != expected) {
          return line;
        }
        final String body = line.substring(mark + 1).trimLeft();
        return body.isEmpty ? line : body;
      })
      .join('\n');
}
