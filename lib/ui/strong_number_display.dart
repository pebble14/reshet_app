// 저장값과 색인 키는 보존하고 단독 Strong 번호를 표시할 때만 사용한다.
final _strong = RegExp(r'^([HhGg])([0-9]+)$');

String displayStrong(String value) {
  final text = value.trim();
  final match = _strong.firstMatch(text);
  if (match == null) return text;
  final n = int.tryParse(match[2]!);
  if (n == null || n < 1) return text;
  return '${match[1]!.toUpperCase()}$n';
}
