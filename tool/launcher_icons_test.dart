// Draws the app's launcher icons from the same AppLogo the app shows, so the icon on
// the phone matches the brand mark. Run it after changing the logo:
//
//   flutter test tool/launcher_icons_test.dart
//
// It writes the Android, iOS and web icon files in place. It lives in tool/, so the
// normal `flutter test` run (test/ only) skips it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hazardradarai/theme/app_theme.dart';
import 'package:hazardradarai/ui/common/app_logo.dart';

const double _master = 1024;

/// Teal background, with the logo in its dark-mode colours (cream and sage).
const Color _background = AppColors.redOrange;

void main() {
  testWidgets('generate launcher icons', (tester) async {
    tester.view.physicalSize = const Size(_master, _master);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Full-bleed square: Android before 8.0, iOS, web, favicon.
    final full = await _render(tester, logoWidth: 0.62, background: _background);
    // Web "maskable": the launcher may crop to a circle, so the logo stays in the middle 80%.
    final maskable = await _render(tester, logoWidth: 0.50, background: _background);
    // Android 8.0+ adaptive foreground: transparent, the logo inside the 66/108 safe zone.
    final foreground = await _render(tester, logoWidth: 0.46, background: null);

    await tester.runAsync(() async {
      const android = 'android/app/src/main/res';
      const legacy = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
      for (final MapEntry(key: density, value: size) in legacy.entries) {
        await _write(full, size, '$android/mipmap-$density/ic_launcher.png');
        await _write(foreground, size * 108 ~/ 48, '$android/mipmap-$density/ic_launcher_foreground.png');
      }

      const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      final name = RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png');
      for (final file in Directory(ios).listSync().whereType<File>()) {
        final match = name.firstMatch(file.uri.pathSegments.last);
        if (match == null) continue;
        final size = (double.parse(match.group(1)!) * int.parse(match.group(2)!)).round();
        await _write(full, size, file.path);
      }

      await _write(full, 192, 'web/icons/Icon-192.png');
      await _write(full, 512, 'web/icons/Icon-512.png');
      await _write(maskable, 192, 'web/icons/Icon-maskable-192.png');
      await _write(maskable, 512, 'web/icons/Icon-maskable-512.png');
      await _write(full, 32, 'web/favicon.png');
    });
  });
}

Future<ui.Image> _render(WidgetTester tester, {required double logoWidth, required Color? background}) async {
  final key = GlobalKey();
  // The logo is 1.12 times as wide as it is tall.
  final iconSize = _master * logoWidth / 1.12;
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: RepaintBoundary(
        key: key,
        child: Container(
          width: _master,
          height: _master,
          color: background ?? Colors.transparent,
          alignment: Alignment.center,
          // The triangle looks low when centred by its box, so lift it a little.
          padding: EdgeInsets.only(bottom: iconSize * 0.08),
          child: AppLogo(iconSize: iconSize, showWordmark: false),
        ),
      ),
    ),
  );
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() => boundary.toImage()))!;
}

Future<void> _write(ui.Image source, int size, String path) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
    source,
    const Rect.fromLTWH(0, 0, _master, _master),
    Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    Paint()..filterQuality = FilterQuality.high,
  );
  final image = await recorder.endRecording().toImage(size, size);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}
