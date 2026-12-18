/// Strong 참조의 방향은 원자료가 제시한 근거이며 연구 승인과 독립적이다.
abstract final class StrongReference {
  static const type = 'strong_reference';
  static const status = 'unknown';
  static const label = 'Strong 원자료 참조';
  static const shortLabel = 'Strong 참조';

  static void validate(String? relationType, String? statusCode) {
    if (relationType == type && statusCode != status) {
      throw StateError('Strong 원자료 참조의 상태는 미정이어야 합니다.');
    }
  }
}
