import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A seat grid produced from an uploaded seat-map image.
class SeatMapDetection {
  final List<List<Map<String, dynamic>>> grid;
  final int rows;
  final int cols;
  final int seatCount;
  final List<int> seatsPerRow;

  /// Downscaled copy of the uploaded chart for the confirmation preview.
  /// Keeping this small prevents a full-resolution decode from exhausting
  /// memory on phones with large camera images.
  final Uint8List preview;

  const SeatMapDetection({
    required this.grid,
    required this.rows,
    required this.cols,
    required this.seatCount,
    required this.seatsPerRow,
    required this.preview,
  });
}

/// Detects the coloured seat tiles in a seat-map image and rebuilds them as an
/// editable grid. Works on cinema charts where each seat is a filled block with
/// a light background: rows are found from horizontal ink projections, seats
/// from vertical runs inside each row, and the runs are snapped to a shared
/// column grid so aisles stay as gaps.
class SeatMapDetector {
  static const int _targetWidth = 1100;
  static const int _targetHeight = 1400;
  static const double _maxScale = 2.0;
  static const int _maxSeatSplit = 6;

  static Future<SeatMapDetection> detect(Uint8List bytes) async {
    ui.Codec codec;
    try {
      // Read the dimensions first so very tall photos cannot allocate a huge
      // RGBA buffer. Small charts are upscaled (up to 2x) so their tiles are
      // easier to separate after resizing.
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final scale = math.min(
        _maxScale,
        math.min(
          _targetWidth / descriptor.width,
          _targetHeight / descriptor.height,
        ),
      );
      final targetWidth = math.max(1, (descriptor.width * scale).round());
      final targetHeight = math.max(1, (descriptor.height * scale).round());
      descriptor.dispose();
      buffer.dispose();
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
    } catch (_) {
      codec = await ui.instantiateImageCodec(bytes, targetWidth: _targetWidth);
    }
    final frame = await codec.getNextFrame();
    codec.dispose();
    final image = frame.image;
    final width = image.width;
    final height = image.height;
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final previewData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      throw StateError('Could not read the image pixels.');
    }
    final preview = previewData == null
        ? Uint8List(0)
        : Uint8List.fromList(previewData.buffer.asUint8List());
    final rgba = byteData.buffer.asUint8List();

    // 1. Ink mask: coloured fills and dark-grey blocks, but not the white
    // background, faint grid lines, or the black row/seat labels.
    final mask = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      final rowOffset = y * width;
      for (var x = 0; x < width; x++) {
        final i = (rowOffset + x) * 4;
        final r = rgba[i];
        final g = rgba[i + 1];
        final b = rgba[i + 2];
        final maxV = math.max(r, math.max(g, b));
        final minV = math.min(r, math.min(g, b));
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        if (minV > 228) continue; // white / near-white page
        if (lum < 72) continue; // black labels and outlines
        if (maxV - minV < 12 && lum > 206) continue; // faint grid lines
        mask[rowOffset + x] = 1;
      }
    }

    // 2. Row bands from the horizontal ink projection.
    final rowInk = List<int>.filled(height, 0);
    for (var y = 0; y < height; y++) {
      final rowOffset = y * width;
      var count = 0;
      for (var x = 0; x < width; x++) {
        if (mask[rowOffset + x] == 1) count++;
      }
      rowInk[y] = count;
    }
    final rowThreshold = math.max(4, (width * 0.012).round());
    final bands = <List<int>>[];
    var y = 0;
    while (y < height) {
      if (rowInk[y] < rowThreshold) {
        y++;
        continue;
      }
      final start = y;
      var last = y;
      var gap = 0;
      while (y + 1 < height) {
        y++;
        if (rowInk[y] >= rowThreshold) {
          last = y;
          gap = 0;
        } else {
          gap++;
          if (gap > 2) break;
        }
      }
      if (last - start + 1 >= 6) {
        if (bands.isNotEmpty && start - bands.last[1] <= 3) {
          bands.last[1] = math.max(bands.last[1], last);
        } else {
          bands.add([start, last]);
        }
      }
    }
    if (bands.isEmpty) {
      return SeatMapDetection(
        grid: const [],
        rows: 0,
        cols: 0,
        seatCount: 0,
        seatsPerRow: const [],
        preview: preview,
      );
    }

    // Keep the larger gaps between sections as blank rows so the imported
    // layout still reads like the chart (Balcony / Stalls / Circle etc.).
    final gaps = <int>[];
    for (var i = 1; i < bands.length; i++) {
      gaps.add(math.max(0, bands[i][0] - bands[i - 1][1] - 1));
    }
    gaps.sort();
    final medianGap = gaps.isEmpty ? 0 : gaps[gaps.length ~/ 2];
    final bandRow = <int>[];
    var layoutRow = 0;
    for (var i = 0; i < bands.length; i++) {
      if (i > 0) {
        final gap = bands[i][0] - bands[i - 1][1] - 1;
        var extra = 0;
        if (medianGap > 0) {
          if (gap > medianGap * 3) {
            extra = 2;
          } else if (gap > medianGap * 1.7) {
            extra = 1;
          }
        }
        layoutRow += 1 + extra;
      }
      bandRow.add(layoutRow);
    }
    final layoutRows = layoutRow + 1;

    // 3. Vertical runs inside every band. A run wider than ~1.25x the row
    // height is split into multiple seats (the "HOUSE FULL" blocks).
    final allRuns = <_Run>[];
    for (var bandIndex = 0; bandIndex < bands.length; bandIndex++) {
      final band = bands[bandIndex];
      final y0 = band[0];
      final y1 = band[1];
      final bandHeight = y1 - y0 + 1;
      final colInk = List<int>.filled(width, 0);
      for (var yy = y0; yy <= y1; yy++) {
        final rowOffset = yy * width;
        for (var x = 0; x < width; x++) {
          if (mask[rowOffset + x] == 1) colInk[x]++;
        }
      }
      final colThreshold = math.max(2, (bandHeight * 0.22).round());
      final rawRuns = <List<int>>[];
      var x = 0;
      while (x < width) {
        if (colInk[x] < colThreshold) {
          x++;
          continue;
        }
        final start = x;
        var last = x;
        var gap = 0;
        while (x + 1 < width) {
          x++;
          if (colInk[x] >= colThreshold) {
            last = x;
            gap = 0;
          } else {
            gap++;
            if (gap > 1) break;
          }
        }
        rawRuns.add([start, last]);
      }

      final anchors = rawRuns
          .where((run) => (run[1] - run[0] + 1) >= bandHeight * 0.55)
          .toList();
      var leftBound = 0;
      var rightBound = width - 1;
      if (anchors.isNotEmpty) {
        leftBound = anchors.map((run) => run[0]).reduce(math.min);
        rightBound = anchors.map((run) => run[1]).reduce(math.max);
      }

      for (final run in rawRuns) {
        // Row letters and section labels sit outside the block of real seats.
        if (anchors.isNotEmpty && (run[1] < leftBound || run[0] > rightBound)) {
          continue;
        }
        final runWidth = run[1] - run[0] + 1;
        // Ignore text fragments and hairline noise.
        if (runWidth < math.max(5, bandHeight * 0.32)) continue;
        if (runWidth > bandHeight * 7) continue;
        var pieces = math.max(1, (runWidth / (bandHeight * 1.25)).round());
        pieces = math.min(pieces, _maxSeatSplit);
        final pieceWidth = runWidth / pieces;
        for (var p = 0; p < pieces; p++) {
          final start = (run[0] + p * pieceWidth).round();
          final end = (run[0] + (p + 1) * pieceWidth).round() - 1;
          if (end - start + 1 < 4) continue;
          allRuns.add(
            _Run(bandIndex: bandIndex, start: start, end: end, y0: y0, y1: y1),
          );
        }
      }
    }
    if (allRuns.isEmpty) {
      return SeatMapDetection(
        grid: const [],
        rows: 0,
        cols: 0,
        seatCount: 0,
        seatsPerRow: const [],
        preview: preview,
      );
    }

    // 4. Shared column grid: cluster seat centres across all rows.
    final widths = allRuns.map((r) => r.width).toList()..sort();
    final medianWidth = widths[widths.length ~/ 2].toDouble();
    final clusters = <_Cluster>[];
    for (final run in allRuns) {
      final centre = run.center;
      _Cluster? nearest;
      var nearestDistance = double.infinity;
      for (final cluster in clusters) {
        final distance = (cluster.center - centre).abs();
        if (distance < nearestDistance) {
          nearest = cluster;
          nearestDistance = distance;
        }
      }
      if (nearest != null && nearestDistance <= medianWidth * 0.55) {
        nearest.add(centre);
      } else {
        clusters.add(_Cluster(centre));
      }
    }
    clusters.sort((a, b) => a.center.compareTo(b.center));
    final cols = clusters.length;
    if (cols == 0) {
      return SeatMapDetection(
        grid: const [],
        rows: 0,
        cols: 0,
        seatCount: 0,
        seatsPerRow: const [],
        preview: preview,
      );
    }
    if (layoutRows > 60 || cols > 90) {
      throw StateError(
        'This chart is too large to map automatically ($layoutRows rows × $cols columns). Crop it to just the seating area and try again.',
      );
    }
    final clusterIndex = <_Cluster, int>{
      for (var i = 0; i < clusters.length; i++) clusters[i]: i,
    };

    // 5. Build the grid.
    final grid = List.generate(
      layoutRows,
      (_) => List.generate(
        cols,
        (_) => <String, dynamic>{
          'type': 'empty',
          'label': '',
          'row_label': '',
          'seat_number': '',
          'col_span': 1,
          'merged': false,
          'manual': false,
          'category_name': '',
        },
      ),
    );
    final seatsPerRow = List<int>.filled(layoutRows, 0);
    for (final run in allRuns) {
      var nearest = clusters.first;
      var nearestDistance = double.infinity;
      for (final cluster in clusters) {
        final distance = (cluster.center - run.center).abs();
        if (distance < nearestDistance) {
          nearest = cluster;
          nearestDistance = distance;
        }
      }
      final x = clusterIndex[nearest]!;
      final bandIndex = run.bandIndex;
      if (bandIndex < 0 || bandIndex >= bands.length) continue;
      final gridY = bandRow[bandIndex];
      final rowLabel = _rowLabel(gridY);
      final colour = _averageColour(rgba, width, mask, run);
      final type = _typeFor(run, medianWidth, colour);
      seatsPerRow[gridY]++;
      final seatNumber = seatsPerRow[gridY];
      grid[gridY][x] = <String, dynamic>{
        'type': type,
        'label': '$rowLabel$seatNumber',
        'row_label': rowLabel,
        'seat_number': '$seatNumber',
        'col_span': 1,
        'merged': false,
        'manual': false,
        'category_name': '',
      };
    }

    final seatCount = seatsPerRow.fold<int>(0, (sum, value) => sum + value);
    if (seatCount > 2500) {
      throw StateError(
        'This chart produced $seatCount seats, which is too many to import. Crop it to the seating area and try again.',
      );
    }
    return SeatMapDetection(
      grid: grid,
      rows: layoutRows,
      cols: cols,
      seatCount: seatCount,
      seatsPerRow: seatsPerRow,
      preview: preview,
    );
  }

  static String _rowLabel(int index) {
    var n = index;
    var label = '';
    do {
      label = String.fromCharCode(65 + (n % 26)) + label;
      n = (n ~/ 26) - 1;
    } while (n >= 0);
    return label;
  }

  static List<int> _averageColour(
    Uint8List rgba,
    int width,
    Uint8List mask,
    _Run run,
  ) {
    final x0 = run.start + ((run.width * 0.28).round());
    final x1 = run.end - ((run.width * 0.28).round());
    final y0 = run.y0 + ((run.height * 0.22).round());
    final y1 = run.y1 - ((run.height * 0.22).round());
    var r = 0;
    var g = 0;
    var b = 0;
    var count = 0;
    for (var y = y0; y <= y1; y++) {
      final rowOffset = y * width;
      for (var x = x0; x <= x1; x++) {
        if (mask[rowOffset + x] != 1) continue;
        final i = (rowOffset + x) * 4;
        final rr = rgba[i];
        final gg = rgba[i + 1];
        final bb = rgba[i + 2];
        final maxV = math.max(rr, math.max(gg, bb));
        final minV = math.min(rr, math.min(gg, bb));
        if (maxV - minV < 8 && maxV > 220) continue; // skip white label text
        if (0.299 * rr + 0.587 * gg + 0.114 * bb < 75)
          continue; // skip dark text
        r += rr;
        g += gg;
        b += bb;
        count++;
      }
    }
    if (count == 0) return const [150, 150, 150];
    return [r ~/ count, g ~/ count, b ~/ count];
  }

  static String _typeFor(_Run run, double medianWidth, List<int> colour) {
    if (run.width > medianWidth * 1.35) return 'recliner';
    final maxV = math.max(colour[0], math.max(colour[1], colour[2])) / 255.0;
    final minV = math.min(colour[0], math.min(colour[1], colour[2])) / 255.0;
    final saturation = maxV <= 0 ? 0.0 : (maxV - minV) / maxV;
    if (saturation < 0.15) return 'standard';
    final hue = _hue(colour[0], colour[1], colour[2]);
    if (hue >= 70 && hue < 265) return 'premium';
    return 'standard';
  }

  static double _hue(int r, int g, int b) {
    final rf = r / 255.0;
    final gf = g / 255.0;
    final bf = b / 255.0;
    final maxV = math.max(rf, math.max(gf, bf));
    final minV = math.min(rf, math.min(gf, bf));
    final delta = maxV - minV;
    if (delta == 0) return 0;
    double hue;
    if (maxV == rf) {
      hue = ((gf - bf) / delta) % 6;
    } else if (maxV == gf) {
      hue = (bf - rf) / delta + 2;
    } else {
      hue = (rf - gf) / delta + 4;
    }
    hue *= 60;
    return hue < 0 ? hue + 360 : hue;
  }
}

class _Run {
  final int bandIndex;
  final int start;
  final int end;
  final int y0;
  final int y1;

  const _Run({
    required this.bandIndex,
    required this.start,
    required this.end,
    required this.y0,
    required this.y1,
  });

  int get width => end - start + 1;
  int get height => y1 - y0 + 1;
  double get center => (start + end) / 2.0;
}

class _Cluster {
  double _sum;
  int _count;

  _Cluster(double first) : _sum = first, _count = 1;

  double get center => _sum / _count;

  void add(double value) {
    _sum += value;
    _count++;
  }
}
