import 'package:flutter/material.dart';
import '../data/models.dart';
import '../l10n/strings.dart';

/// Les six premiers visuels ont été générés par IA ; les autres sont des
/// illustrations vectorielles originales (tools/generate_place_illustrations.py).
const _aiAssets = {
  'makkah_art', 'hira_art', 'thawr_art', 'madinah_oasis_art', 'hejaz_plain_art', 'khaybar_art',
};

String placeImageCaption(Place place) {
  if (place.imageAsset == null) return '';
  return switch (Strings.lang) {
    'en' => place.imageAssetCaptionEn ?? place.imageAssetCaptionFr ?? '',
    'ar' => place.imageAssetCaptionAr ?? place.imageAssetCaptionFr ?? '',
    _ => place.imageAssetCaptionFr ?? '',
  };
}

String placeImageCreditLine(Place place) {
  final asset = place.imageAsset ?? '';
  if (asset.contains('_game')) return tr('image_credit_game');
  final ai = _aiAssets.any(asset.contains);
  return tr(ai ? 'image_credit_ai' : 'image_credit_original');
}

/// Image d'un lieu, toujours locale : l'application reste illustrée sans Internet.
class PlaceImage extends StatelessWidget {
  final Place place;
  final double? width;
  final double height;
  final BoxFit fit;

  const PlaceImage({
    super.key,
    required this.place,
    this.width,
    this.height = 180,
    this.fit = BoxFit.cover,
  });

  Widget _placeholder(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cs.primary.withOpacity(.25), cs.secondary.withOpacity(.35)],
        ),
      ),
      child: Center(child: Icon(Icons.landscape_rounded, size: 40, color: cs.primary)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asset = place.imageAsset;
    if (asset == null || asset.isEmpty) return _placeholder(context);
    return Image.asset(
      asset,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => _placeholder(context),
    );
  }
}
