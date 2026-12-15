import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config.dart';
import '../util.dart';

/// A QR code to show classmates so they can get the app: the newest APK on
/// Android, the website (to add to the Home Screen) on iPhone.
class ShareAppScreen extends StatefulWidget {
  const ShareAppScreen({super.key});

  @override
  State<ShareAppScreen> createState() => _ShareAppScreenState();
}

class _ShareAppScreenState extends State<ShareAppScreen> {
  var _iphone = defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // `?install` opens the Home Screen guide straight away.
    final link = _iphone ? '${AppConfig.webUrl}?install' : AppConfig.apkDownloadUrl;
    return Scaffold(
      appBar: AppBar(title: const Text('Share the app')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.android), label: Text('Android')),
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.phone_iphone),
                      label: Text('iPhone'),
                    ),
                  ],
                  selected: {_iphone},
                  onSelectionChanged: (s) => setState(() => _iphone = s.single),
                ),
                const SizedBox(height: 24),
                // Always dark on white, whatever the theme: cameras read that best.
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: scheme.primary, width: 3),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          QrImageView(
                            data: link,
                            padding: EdgeInsets.zero,
                            backgroundColor: Colors.white,
                            // High error correction: the bunny may cover the middle.
                            errorCorrectionLevel: QrErrorCorrectLevel.H,
                            eyeStyle: const QrEyeStyle(
                              eyeShape: QrEyeShape.square,
                              color: Color(0xFF28211E),
                            ),
                            dataModuleStyle: const QrDataModuleStyle(
                              dataModuleShape: QrDataModuleShape.square,
                              color: Color(0xFF28211E),
                            ),
                            semanticsLabel: 'QR code for $link',
                          ),
                          FractionallySizedBox(
                            widthFactor: 0.22,
                            heightFactor: 0.22,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Image.asset('assets/icon/logo.png'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Scan with the phone\'s camera',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  _iphone
                      ? 'Opens the website in Safari with steps to add it to the Home Screen.'
                      : 'Downloads ClassNotes.apk. Open it and allow "Install unknown apps" '
                            'when asked.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: link));
                      if (context.mounted) showSnack(context, 'Link copied');
                    },
                    icon: const Icon(Icons.link_rounded),
                    label: const Text('Copy link'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
