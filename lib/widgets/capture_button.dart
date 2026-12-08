import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../features/diary/openmoji.dart';
import '../theme.dart';

/// Home capture button (spec 014, feedback F-25): the OpenMoji "camera"
/// emoji on a 72 px paper circle with a soft shadow — same look in light and
/// dark theme, like the sticker tiles.
class CaptureButton extends StatelessWidget {
  const CaptureButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  /// OpenMoji "camera" (U+1F4F7).
  static const cameraHexcode = '1F4F7';

  @override
  Widget build(BuildContext context) {
    return EmojiCircleButton(
      hexcode: cameraHexcode,
      label: 'Capture moment',
      onPressed: onPressed,
    );
  }
}

/// An OpenMoji emoji on a paper circle with a soft shadow (specs 014, 018).
/// Faded and inactive when [onPressed] is null.
class EmojiCircleButton extends StatelessWidget {
  const EmojiCircleButton({
    super.key,
    required this.hexcode,
    required this.label,
    required this.onPressed,
    this.size = 72,
    this.iconSize = 48,
  });

  final String hexcode;
  final String label;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Material(
          color: AppColors.pagePaper,
          shape: const CircleBorder(),
          elevation: enabled ? 3 : 0,
          shadowColor: const Color(0x55000000),
          child: InkResponse(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: SvgPicture.asset(
                  openMojiAsset(hexcode),
                  width: iconSize,
                  height: iconSize,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
