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
    return Semantics(
      button: true,
      label: 'Capture moment',
      child: Material(
        color: AppColors.pagePaper,
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: const Color(0x55000000),
        child: InkResponse(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox.square(
            dimension: 72,
            child: Center(
              child: SvgPicture.asset(
                openMojiAsset(cameraHexcode),
                width: 48,
                height: 48,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
