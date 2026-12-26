import '../word/meaning_approval.dart';

class HomeSearchResultDisplayItem {
  final MeaningStatus? approvalStatus;
  final String wordId;

  HomeSearchResultDisplayItem withStatus(MeaningStatus? status) =>
      HomeSearchResultDisplayItem(
        wordId: wordId,
        approvalStatus: status,
        displayStrongNumber: displayStrongNumber,
        representativeSpelling: representativeSpelling,
        representativeTransliteration: representativeTransliteration,
        representativePronunciation: representativePronunciation,
        subtitleMeaning: subtitleMeaning,
      );

  String get searchSubtitle => [
    if (approvalStatus != null) approvalStatus!.label,
    if (subtitleMeaning?.isNotEmpty == true) subtitleMeaning!,
  ].join(' · ');

  final String? displayStrongNumber;
  final String? representativeSpelling;
  final String? representativeTransliteration;
  final String? representativePronunciation;
  final String? subtitleMeaning;

  const HomeSearchResultDisplayItem({
    required this.wordId,
    this.approvalStatus,
    this.displayStrongNumber,
    this.representativeSpelling,
    this.representativeTransliteration,
    this.representativePronunciation,
    this.subtitleMeaning,
  });
}
