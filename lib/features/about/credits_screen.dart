import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../diary/openmoji.dart';

/// Attribution for third-party assets (spec 013). OpenMoji's CC BY-SA 4.0
/// license requires visible credit.
class CreditsScreen extends StatelessWidget {
  const CreditsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget row(
      String title,
      String body,
      String license, {
      VoidCallback? onTap,
    }) => InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outline)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(body, style: const TextStyle(fontSize: 14, height: 1.45)),
            const SizedBox(height: 4),
            Text(
              license,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Credits')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
              children: [
                for (final hex in ['1F600', '1F431', '1F308', '2615', 'E010'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SvgPicture.asset(
                      openMojiAsset(hex),
                      width: 40,
                      height: 40,
                    ),
                  ),
              ],
            ),
          ),
          row(
            'OpenMoji',
            'All emoji stickers designed by OpenMoji – the open-source emoji and icon project.',
            'License: CC BY-SA 4.0 · openmoji.org',
          ),
          row(
            'Space Grotesk',
            'Heading typeface by Florian Karsten.',
            'License: SIL Open Font License 1.1',
          ),
          row('Built-in stickers & logo', 'Drawn for moments.', '© moments'),
          row(
            'Open-source software',
            'Flutter and the packages used by the app.',
            'View licenses →',
            onTap: () =>
                showLicensePage(context: context, applicationName: 'moments'),
          ),
        ],
      ),
    );
  }
}
