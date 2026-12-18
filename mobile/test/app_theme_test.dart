import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uth_room_booking/features/auth/models/user_role.dart';
import 'package:uth_room_booking/features/profile/presentation/app_permissions_page.dart';
import 'package:uth_room_booking/features/profile/presentation/profile_support_page.dart';
import 'package:uth_room_booking/theme/app_colors.dart';
import 'package:uth_room_booking/theme/app_theme.dart';

void main() {
  testWidgets(
    'profile settings and support pages use the shared AppBar gradient',
    (tester) async {
      for (final page in const [
        AppPermissionsPage(),
        ProfileSupportPage(role: UserRole.student, terms: false),
        ProfileSupportPage(role: UserRole.student, terms: true),
      ]) {
        await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page));
        await tester.pumpAndSettle();
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        final background = appBar.flexibleSpace! as DecoratedBox;
        expect(
          (background.decoration as BoxDecoration).gradient,
          AppColors.appBarGradient,
        );
        expect(appBar.foregroundColor, Colors.white);
      }
    },
  );

  testWidgets(
    'primary buttons share a gradient and disabled buttons stay flat',
    (tester) async {
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Column(
                children: [
                  SizedBox(
                    width: 200,
                    child: FilledButton(
                      onPressed: () {},
                      child: const Text('Gửi'),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: ElevatedButton(
                      onPressed: () {},
                      child: const Text('Đăng nhập'),
                    ),
                  ),
                  const SizedBox(
                    width: 200,
                    child: FilledButton(onPressed: null, child: Text('Chờ')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final filled = tester.getRect(find.widgetWithText(FilledButton, 'Gửi'));
      final elevated = tester.getRect(find.byType(ElevatedButton));
      final filledSurface = tester.getRect(
        find
            .descendant(
              of: find.widgetWithText(FilledButton, 'Gửi'),
              matching: find.byType(Material),
            )
            .first,
      );
      final elevatedSurface = tester.getRect(
        find
            .descendant(
              of: find.byType(ElevatedButton),
              matching: find.byType(Material),
            )
            .first,
      );
      final disabled = tester.getRect(find.widgetWithText(FilledButton, 'Chờ'));
      await tester.runAsync(() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        int greenAt(Offset point) => bytes.getUint8(
          (point.dy.round() * image.width + point.dx.round()) * 4 + 1,
        );
        int horizontalContrast(Rect rect) =>
            greenAt(Offset(rect.left + 20, rect.center.dy)) -
            greenAt(Offset(rect.right - 20, rect.center.dy));

        expect(horizontalContrast(filled), greaterThan(8));
        expect(horizontalContrast(elevated), greaterThan(8));
        expect(horizontalContrast(disabled).abs(), lessThan(3));
        int redAt(Offset point) => bytes.getUint8(
          (point.dy.round() * image.width + point.dx.round()) * 4,
        );
        for (final surface in [filledSurface, elevatedSurface]) {
          expect(redAt(surface.topLeft + const Offset(1, 1)), greaterThan(180));
          expect(
            redAt(Offset(surface.center.dx, surface.top + 3)),
            lessThan(60),
          );
        }
        image.dispose();
      });
    },
  );
}
