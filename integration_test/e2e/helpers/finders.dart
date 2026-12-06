import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the Image showing an asset whose path ends with [fileName],
/// e.g. findAsset('alarm.png') matches 'assets/icons/alarm.png'.
/// The app uses PNG icons from assets/icons/, so find.byIcon can't see them.
///
/// Matches Image only: ImageIcon builds an Image inside itself, so matching
/// both would find every icon twice. This one finder covers Image.asset(...)
/// and ImageIcon(AssetImage(...)).
Finder findAsset(String fileName) => find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          (_assetName(widget.image)?.endsWith(fileName) ?? false),
      description: 'asset image "$fileName"',
    );

/// Asset path behind an image provider, unwrapping ResizeImage
/// (used when Image.asset is given cacheWidth / cacheHeight).
String? _assetName(ImageProvider? provider) => switch (provider) {
      AssetImage(:final assetName) => assetName,
      ExactAssetImage(:final assetName) => assetName,
      ResizeImage(:final imageProvider) => _assetName(imageProvider),
      _ => null,
    };
