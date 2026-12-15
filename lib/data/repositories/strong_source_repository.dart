import 'dart:convert';

import 'package:flutter/services.dart';

typedef StrongPiece = ({String text, String? target});

class StrongSourceRepository {
  const StrongSourceRepository();

  static String? normalize(String raw) {
    final match = RegExp(r'^([HG])(\d+)$').firstMatch(raw.trim().toUpperCase());
    if (match == null) return null;
    final n = int.tryParse(match[2]!);
    return n == null || n < 1 ? null : '${match[1]}$n';
  }

  Future<List<StrongPiece>?> read(String raw, {AssetBundle? bundle}) async {
    final key = normalize(raw);
    if (key == null) return null;
    final number = int.parse(key.substring(1));
    if (number > (key.startsWith('H') ? 8674 : 5624)) return null;
    final path = 'assets/strong_v1/${key[0]}${number ~/ 500}.json';
    final data = await (bundle ?? rootBundle).loadString(path, cache: false);
    final rows = jsonDecode(data) as Map<String, dynamic>;
    final pieces = rows[key] as List?;
    return pieces
        ?.map<StrongPiece>(
          (piece) => switch (piece) {
            String text => (text: text, target: null),
            [String text, String target] => (text: text, target: target),
            _ => throw const FormatException('Strong 원자료 형식 오류'),
          },
        )
        .toList(growable: false);
  }
}
