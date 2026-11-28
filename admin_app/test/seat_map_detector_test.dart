import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:konkani_admin/services/seat_map_detector.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('detects rows, seats and the aisle gap', () async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 900, 640),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );

    const seatWidth = 44.0;
    const seatHeight = 34.0;
    const rowGap = 30.0;
    const seatGap = 18.0;
    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 8; col++) {
        final aisle = col >= 4 ? 40.0 : 0.0;
        final x = 70.0 + col * (seatWidth + seatGap) + aisle;
        final y = 60.0 + row * (seatHeight + rowGap);
        canvas.drawRRect(
          ui.RRect.fromRectAndRadius(
            ui.Rect.fromLTWH(x, y, seatWidth, seatHeight),
            const ui.Radius.circular(5),
          ),
          ui.Paint()
            ..color = row.isEven
                ? const ui.Color(0xFF2BB3A3)
                : const ui.Color(0xFFE08A2E),
        );
      }
    }

    final image = await recorder.endRecording().toImage(900, 640);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    expect(png, isNotNull);
    final bytes = Uint8List.fromList(png!.buffer.asUint8List());

    final detection = await SeatMapDetector.detect(bytes);
    // ignore: avoid_print
    print('rows=${detection.rows} cols=${detection.cols} seats=${detection.seatCount} perRow=${detection.seatsPerRow}');
    expect(detection.rows, 5);
    expect(detection.seatCount, 40);
    expect(detection.cols, 8);
    expect(detection.seatsPerRow.every((count) => count == 8), isTrue);
  });
}
