import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api.dart';
import '../services/seat_map_detector.dart';
import '../widgets/app_toast.dart';
import '../widgets/skeleton.dart';

import 'package:tabler_icons_plus/tabler_icons_plus.dart';

class SeatBuilderScreen extends StatefulWidget {
  final String token;
  final String? initialTheatreId;
  const SeatBuilderScreen({
    super.key,
    required this.token,
    this.initialTheatreId,
  });

  @override
  State<SeatBuilderScreen> createState() => _SeatBuilderScreenState();
}

class _SeatBuilderScreenState extends State<SeatBuilderScreen> {
  List<dynamic> _theatres = [];
  List<dynamic> _auditoriums = [];
  String? _theatreId;
  String? _auditoriumId;
  String _view = 'theaters'; // theaters | auditoriums | builder
  bool _loadingTheatres = true;
  bool _loadingAuditoriums = false;
  bool _loadingLayout = false;
  bool _importing = false;
  double _zoom = 1.0;

  List<List<Map<String, dynamic>>> _grid = [];
  int _rows = 10;
  int _cols = 12;
  final _rowsCtrl = TextEditingController(text: '10');
  final _colsCtrl = TextEditingController(text: '12');
  final _aisleColCtrl = TextEditingController(text: '6');
  final _aisleRowCtrl = TextEditingController(text: '6');

  final Map<int, TextEditingController> _rowLabelCtrls = {};

  String _paintTool = 'cycle';
  String _numberingMode = 'compact';
  String _numberingDir = 'ltr';
  bool _useRowLetters = false;

  static const _seatTypes = [
    'standard',
    'premium',
    'recliner',
    'wheelchair',
    'gap',
    'disabled',
    'empty',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialTheatreId != null) {
      _theatreId = widget.initialTheatreId;
      _view = 'auditoriums';
    }
    _loadTheatres().then((_) {
      if (widget.initialTheatreId != null) _loadAuditoriums();
    });
  }

  Future<void> _loadTheatres() async {
    if (mounted) setState(() => _loadingTheatres = true);
    try {
      final t = await Api.getTheatres(widget.token);
      setState(() => _theatres = t);
      if (t.isNotEmpty && _theatreId == null) {
        _theatreId = t[0]['id'];
        await _loadAuditoriums();
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingTheatres = false);
    }
  }

  Future<void> _loadAuditoriums() async {
    if (_theatreId == null) {
      if (mounted) setState(() => _loadingAuditoriums = false);
      return;
    }
    if (mounted) setState(() => _loadingAuditoriums = true);
    try {
      final a = await Api.getAuditoriums(widget.token, _theatreId!);
      setState(() => _auditoriums = a);
      if (a.isNotEmpty && _auditoriumId == null) {
        _auditoriumId = a[0]['id'];
        await _loadLayout();
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingAuditoriums = false);
    }
  }

  Future<void> _openTheaterModal(dynamic t) async {
    setState(() {
      _theatreId = t['id'];
      _auditoriumId = null;
      _auditoriums = [];
      _grid = [];
    });
    await _loadAuditoriums();
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: const BoxDecoration(
          color: Color(0xFF131315),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: Color(0xFF2a2a2e))),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF333338),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t['name'] ?? 'Theater',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF4F4F5),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.pop(ctx),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1b1b1d),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF2a2a2e)),
                      ),
                      child: const Icon(
                        TablerIcons.x,
                        size: 14,
                        color: Color(0xFF8e8e96),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: const Color(0xFF2a2a2e)),
            Expanded(
              child: _auditoriums.isEmpty
                  ? const Center(
                      child: Text(
                        'No auditoriums yet',
                        style: TextStyle(color: Color(0xFFA1A1AA)),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _auditoriums.length,
                      itemBuilder: (_, i) {
                        final a = _auditoriums[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF222226),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF2C2C32)),
                          ),
                          child: ListTile(
                            title: Text(
                              a['name'] ?? '',
                              style: const TextStyle(
                                color: Color(0xFFF4F4F5),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              a['active_version'] != null
                                  ? 'Layout v${a['active_version']} - ${a['seat_count']} seats'
                                  : 'No layout yet',
                              style: const TextStyle(
                                color: Color(0xFFA1A1AA),
                                fontSize: 11,
                              ),
                            ),
                            onTap: () async {
                              Navigator.pop(ctx);
                              setState(() {
                                _auditoriumId = a['id'];
                                _view = 'builder';
                              });
                              await _loadLayout();
                            },
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _addAuditorium();
                    if (mounted) _openTheaterModal(t);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC8FF1F),
                    foregroundColor: const Color(0xFF171B1F),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Add Auditorium',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addTheatre() async {
    final nameCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Theater'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              controller: addrCtrl,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.createTheatre(
        widget.token,
        nameCtrl.text.trim(),
        addrCtrl.text.trim().isEmpty ? null : addrCtrl.text.trim(),
      );
      await _loadTheatres();
    } catch (e) {
      if (mounted) {
        final detail = e.toString().replaceFirst('Exception: ', '');
        AppToast.show(
          context,
          'Could not add theatre. $detail',
          type: AppToastType.error,
        );
      }
    }
  }

  Future<void> _editTheatre(Map<String, dynamic> t) async {
    final nameCtrl = TextEditingController(text: t['name'] ?? '');
    final addrCtrl = TextEditingController(text: t['address'] ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Theater'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            TextField(
              controller: addrCtrl,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.updateTheatre(
        widget.token,
        t['id'],
        nameCtrl.text.trim(),
        addrCtrl.text.trim().isEmpty ? null : addrCtrl.text.trim(),
      );
      await _loadTheatres();
    } catch (e) {
      if (mounted) {
        final detail = e.toString().replaceFirst('Exception: ', '');
        AppToast.show(
          context,
          'Could not update theatre. $detail',
          type: AppToastType.error,
        );
      }
    }
  }

  Future<void> _deleteTheatre(Map<String, dynamic> t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Theater'),
        content: Text('Delete ${t['name']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.deleteTheatre(widget.token, t['id']);
      if (_theatreId == t['id']) {
        _theatreId = null;
        _auditoriums = [];
        _auditoriumId = null;
        _grid = [];
      }
      await _loadTheatres();
    } catch (e) {
      if (mounted) {
        final detail = e.toString().replaceFirst('Exception: ', '');
        AppToast.show(
          context,
          'Could not delete theatre. $detail',
          type: AppToastType.error,
        );
      }
    }
  }

  Future<void> _loadLayout() async {
    if (_auditoriumId == null) {
      if (mounted) setState(() => _loadingLayout = false);
      return;
    }
    if (mounted) setState(() => _loadingLayout = true);
    try {
      final res = await Api.getLayout(widget.token, _auditoriumId!);
      final seats = (res['seats'] as List<dynamic>?) ?? [];
      if (seats.isNotEmpty) {
        final maxY = seats
            .map((s) => (s['y'] as num).toInt())
            .reduce((a, b) => a > b ? a : b);
        final maxX = seats
            .map((s) => (s['x'] as num).toInt())
            .reduce((a, b) => a > b ? a : b);
        final g = List.generate(
          maxY + 1,
          (_) => List.generate(
            maxX + 1,
            (_) => <String, dynamic>{
              'type': 'empty',
              'label': '',
              'row_label': '',
              'seat_number': '',
              'col_span': 1,
              'merged': false,
              'manual': false,
            },
          ),
        );
        for (final s in seats) {
          final y = (s['y'] as num).toInt();
          final x = (s['x'] as num).toInt();
          g[y][x] = {
            'type': _seatToType(s),
            'label': s['seat_key'] ?? '',
            'row_label': s['row_label'] ?? '',
            'seat_number': s['seat_number'] ?? '',
            'col_span': (s['col_span'] as num?)?.toInt() ?? 1,
            'merged': false,
            'manual': true,
            'category_name': (s['category_name'] ?? '').toString(),
          };
        }
        _useRowLetters = g.any(
          (r) => r.any((c) => (c['row_label'] ?? '').toString().isNotEmpty),
        );
        setState(() {
          _grid = g;
          _rows = g.length;
          _cols = g.isEmpty ? 12 : g[0].length;
          _rowsCtrl.text = _rows.toString();
          _colsCtrl.text = _cols.toString();
        });
        _rowLabelCtrls.clear();
        for (int y = 0; y < _grid.length; y++) {
          _rowLabelCtrls[y] = TextEditingController(
            text: _grid[y].isNotEmpty ? (_grid[y][0]['row_label'] ?? '') : '',
          );
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingLayout = false);
    }
  }

  String _seatToType(Map<String, dynamic> s) {
    if (s['seat_type'] == 'gap') return 'gap';
    if (s['accessible'] == true) return 'wheelchair';
    final category = (s['category_name'] ?? '').toString().toLowerCase();
    if (category.contains('reclin')) return 'recliner';
    if (category.contains('wheel') ||
        category.contains('handicap') ||
        category.contains('access')) {
      return 'wheelchair';
    }
    if (category.contains('premium') ||
        category.contains('prime') ||
        category.contains('gold') ||
        category.contains('platinum') ||
        category.contains('royal') ||
        category.contains('balcony')) {
      return 'premium';
    }
    return 'standard';
  }

  String _rowLabel(int y) {
    int n = y;
    String label = '';
    do {
      label = String.fromCharCode(65 + (n % 26)) + label;
      n = (n / 26).floor() - 1;
    } while (n >= 0);
    return label;
  }

  void _applySeatType(Map<String, dynamic> cell, String type, int x, int y) {
    cell['type'] = type;
    cell['category_name'] = '';
    if (type == 'gap' || type == 'empty') {
      cell['label'] = '';
      cell['seat_number'] = '';
    }
    if (type == 'gap' || type == 'empty') {
      _numberingMode = 'compact';
    }
    if (cell['col_span'] == null) cell['col_span'] = 1;
    _renumberRow(y);
  }

  void _renumberRow(int y) {
    if (y < 0 || y >= _grid.length) return;
    final rl = _useRowLetters ? _rowLabel(y) : '';
    final cols = _grid[y].length;
    final activeIndices = <int>[];
    for (int x = 0; x < cols; x++) {
      final t = _grid[y][x]['type'];
      if (t != 'gap' && t != 'empty') activeIndices.add(x);
    }
    final activeCount = activeIndices.length;

    Map<int, int> compactMap = {};
    if (_numberingMode == 'compact') {
      if (_numberingDir == 'ltr') {
        for (int i = 0; i < activeIndices.length; i++)
          compactMap[activeIndices[i]] = i + 1;
      } else {
        for (int i = 0; i < activeIndices.length; i++)
          compactMap[activeIndices[i]] = activeCount - i;
      }
    }

    for (int x = 0; x < cols; x++) {
      final cell = _grid[y][x];
      final t = cell['type'];
      if (t == 'gap' || t == 'empty') {
        cell['label'] = '';
        cell['seat_number'] = '';
        cell['row_label'] = cell['row_label'] ?? rl;
        continue;
      }
      int num;
      if (_numberingMode == 'fixed') {
        num = _numberingDir == 'ltr' ? (x + 1) : (cols - x);
      } else {
        num = compactMap[x]!;
      }
      cell['row_label'] = rl;
      cell['seat_number'] = num.toString();
      if (cell['manual'] != true) {
        cell['label'] = rl.isNotEmpty ? '$rl$num' : '$num';
      }
    }
  }

  void _buildGrid() {
    final r = int.tryParse(_rowsCtrl.text) ?? 10;
    final c = int.tryParse(_colsCtrl.text) ?? 12;
    if (r <= 0 || c <= 0) return;
    final old = _grid;
    final g = List.generate(r, (y) {
      return List.generate(c, (x) {
        if (y < old.length &&
            x < (old[y].length) &&
            old[y][x]['type'] != 'empty') {
          final cell = Map<String, dynamic>.from(old[y][x]);
          cell['manual'] = cell['manual'] == true;
          cell['col_span'] = cell['col_span'] ?? 1;
          return cell;
        }
        return <String, dynamic>{
          'type': 'standard',
          'label': '',
          'row_label': '',
          'seat_number': '',
          'col_span': 1,
          'merged': false,
          'manual': false,
        };
      });
    });
    setState(() {
      _grid = g;
      _rows = r;
      _cols = c;
    });
    _rowLabelCtrls.clear();
    for (int y = 0; y < _grid.length; y++) {
      _rowLabelCtrls[y] = TextEditingController(
        text: _grid[y].isNotEmpty ? (_grid[y][0]['row_label'] ?? '') : '',
      );
    }
    for (int y = 0; y < _grid.length; y++) _renumberRow(y);
    setState(() {});
  }

  void _insertAisleCol() {
    if (_grid.isEmpty) return;
    final col = (int.tryParse(_aisleColCtrl.text) ?? 1) - 1;
    if (col < 0 || col > _grid[0].length) return;
    for (int y = 0; y < _grid.length; y++) {
      _grid[y].insert(col, <String, dynamic>{
        'type': 'gap',
        'label': '',
        'row_label': '',
        'seat_number': '',
        'col_span': 1,
        'merged': false,
        'manual': false,
      });
    }
    _cols = _grid[0].length;
    _colsCtrl.text = _cols.toString();
    _numberingMode = 'compact';
    for (int y = 0; y < _grid.length; y++) _renumberRow(y);
    setState(() {});
  }

  void _removeAisleCol() {
    if (_grid.isEmpty) return;
    final col = (int.tryParse(_aisleColCtrl.text) ?? 1) - 1;
    if (col < 0 || col >= _grid[0].length) return;
    final allGap = _grid.every(
      (row) => row[col]['type'] == 'gap' || row[col]['type'] == 'empty',
    );
    if (!allGap) {
      AppToast.show(
        context,
        'This column still contains seats. Clear it first.',
        type: AppToastType.error,
      );
      return;
    }
    for (int y = 0; y < _grid.length; y++) _grid[y].removeAt(col);
    _cols = _grid[0].length;
    _colsCtrl.text = _cols.toString();
    for (int y = 0; y < _grid.length; y++) _renumberRow(y);
    setState(() {});
  }

  void _insertAisleRow() {
    if (_grid.isEmpty) return;
    final row = (int.tryParse(_aisleRowCtrl.text) ?? 1) - 1;
    if (row < 0 || row > _grid.length) return;
    final cols = _grid[0].length;
    final newRow = List.generate(
      cols,
      (_) => <String, dynamic>{
        'type': 'gap',
        'label': '',
        'row_label': '',
        'seat_number': '',
        'col_span': 1,
        'merged': false,
        'manual': false,
      },
    );
    _grid.insert(row, newRow);
    _rows = _grid.length;
    _rowsCtrl.text = _rows.toString();
    for (int y = 0; y < _grid.length; y++) _renumberRow(y);
    setState(() {});
  }

  void _removeAisleRow() {
    if (_grid.isEmpty) return;
    final row = (int.tryParse(_aisleRowCtrl.text) ?? 1) - 1;
    if (row < 0 || row >= _grid.length) return;
    final allGap = _grid[row].every(
      (c) => c['type'] == 'gap' || c['type'] == 'empty',
    );
    if (!allGap) {
      AppToast.show(
        context,
        'This row still contains seats. Clear it first.',
        type: AppToastType.error,
      );
      return;
    }
    _grid.removeAt(row);
    _rows = _grid.length;
    _rowsCtrl.text = _rows.toString();
    for (int y = 0; y < _grid.length; y++) _renumberRow(y);
    setState(() {});
  }

  Future<void> _save() async {
    if (_auditoriumId == null) return;
    try {
      await Api.saveLayout(
        widget.token,
        _auditoriumId!,
        _grid.length,
        _grid.isEmpty ? 0 : _grid[0].length,
        _grid,
      );
      if (mounted) {
        AppToast.show(
          context,
          'Seat layout saved.',
          type: AppToastType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        final detail = e.toString().replaceFirst('Exception: ', '');
        AppToast.show(
          context,
          'Could not save the layout. $detail',
          type: AppToastType.error,
        );
      }
    }
  }

  String _findCategory(List<String> names, List<String> keywords) {
    for (final name in names) {
      final lower = name.toLowerCase();
      for (final keyword in keywords) {
        if (lower.contains(keyword)) return name;
      }
    }
    return names.isEmpty ? '' : names.first;
  }

  String _categoryForType(String type, List<String> names) {
    switch (type) {
      case 'recliner':
        return _findCategory(names, const ['recliner']);
      case 'wheelchair':
      case 'disabled':
        return _findCategory(names, const ['handicap', 'wheel', 'access']);
      case 'premium':
        return _findCategory(names, const [
          'premium',
          'prime',
          'gold',
          'platinum',
          'royal',
          'balcony',
        ]);
      default:
        return _findCategory(names, const ['classic', 'standard', 'normal']);
    }
  }

  String _typeForCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('reclin')) return 'recliner';
    if (lower.contains('wheel') ||
        lower.contains('handicap') ||
        lower.contains('access')) {
      return 'wheelchair';
    }
    if (lower.contains('premium') ||
        lower.contains('prime') ||
        lower.contains('gold') ||
        lower.contains('platinum') ||
        lower.contains('royal') ||
        lower.contains('balcony')) {
      return 'premium';
    }
    return 'standard';
  }

  String _defaultCategoryForRow(
    List<Map<String, dynamic>> row,
    List<String> names,
  ) {
    for (final cell in row) {
      final type = cell['type']?.toString();
      if (type != null && type != 'empty' && type != 'gap') {
        return _categoryForType(type, names);
      }
    }
    return names.isEmpty ? '' : names.first;
  }

  Future<void> _importSeatMap() async {
    if (_importing) return;
    final picker = ImagePicker();
    final XFile? file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 88,
    );
    if (file == null) return;
    setState(() => _importing = true);
    try {
      final bytes = await file.readAsBytes();
      final detection = await SeatMapDetector.detect(bytes);
      if (!mounted) return;
      if (detection.seatCount == 0) {
        AppToast.show(
          context,
          'No seats found. Use a clearer seat-map image or build the grid manually.',
          type: AppToastType.error,
        );
        return;
      }
      final use = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E2227),
          title: const Text(
            'Seat map detected',
            style: TextStyle(color: Color(0xFFF4F4F5)),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      detection.preview.isEmpty ? bytes : detection.preview,
                      height: 240,
                      fit: BoxFit.contain,
                      cacheWidth: 1000,
                      gaplessPlayback: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${detection.seatCount} seats · ${detection.rows} rows · ${detection.cols} columns',
                    style: const TextStyle(
                      color: Color(0xFFF4F4F5),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Aisles and section gaps are kept. Next, give each row its category.',
                    style: TextStyle(
                      color: Color(0xFFA1A1AA),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'This replaces the current grid (unsaved changes will be lost).',
                    style: TextStyle(color: Color(0xFFF2B84B), fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC8FF1F),
                foregroundColor: const Color(0xFF171B1F),
              ),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (use == true && mounted) {
        final categories = await _assignCategories(detection);
        if (categories != null && mounted) {
          _applyImportedLayout(detection, categories);
        }
      }
    } catch (e) {
      if (mounted) {
        final detail = e.toString().replaceFirst('Exception: ', '');
        AppToast.show(
          context,
          'Could not read that image. ${detail.length > 120 ? '${detail.substring(0, 120)}…' : detail}',
          type: AppToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<Map<int, String>?> _assignCategories(
    SeatMapDetection detection,
  ) async {
    var categoryNames = <String>[
      'Classic',
      'Premium',
      'Prime',
      'Recliner',
      'Handicapped',
    ];
    try {
      final fetched = await Api.getCategories(widget.token);
      final names = fetched
          .map(
            (item) => item is Map ? (item['name'] ?? '').toString().trim() : '',
          )
          .where((name) => name.isNotEmpty)
          .toList();
      if (names.isNotEmpty) categoryNames = names;
    } catch (_) {}
    final rowCategories = <int, String>{
      for (var y = 0; y < detection.rows; y++)
        y: _defaultCategoryForRow(detection.grid[y], categoryNames),
    };
    var bulkCategory = '';
    var categoryError = '';
    var addingCategory = false;
    final newCategoryCtrl = TextEditingController();
    final result = await showDialog<Map<int, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E2227),
            title: const Text(
              'Assign seat categories',
              style: TextStyle(color: Color(0xFFF4F4F5)),
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${detection.rows} rows · ${detection.seatCount} seats',
                      style: const TextStyle(
                        color: Color(0xFFF4F4F5),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Pick a category for each row. Add Gold, Platinum or any custom category below.',
                      style: TextStyle(
                        color: Color(0xFFA1A1AA),
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: bulkCategory.isEmpty ? null : bulkCategory,
                      decoration: const InputDecoration(
                        labelText: 'Set all rows to',
                      ),
                      dropdownColor: const Color(0xFF252A30),
                      style: const TextStyle(
                        color: Color(0xFFF4F4F5),
                        fontSize: 12,
                      ),
                      items: categoryNames
                          .map(
                            (name) => DropdownMenuItem(
                              value: name,
                              child: Text(name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          bulkCategory = value;
                          for (var y = 0; y < detection.rows; y++) {
                            if (detection.seatsPerRow[y] > 0) {
                              rowCategories[y] = value;
                            }
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(detection.rows, (y) {
                      final count = detection.seatsPerRow[y];
                      if (count == 0) {
                        return const Divider(
                          height: 16,
                          color: Color(0xFF2C2C32),
                        );
                      }
                      final selected =
                          rowCategories[y] ??
                          (categoryNames.isNotEmpty
                              ? categoryNames.first
                              : null);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                _rowLabel(y),
                                style: const TextStyle(
                                  color: Color(0xFFC8FF1F),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 62,
                              child: Text(
                                '$count seats',
                                style: const TextStyle(
                                  color: Color(0xFFA1A1AA),
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            const Spacer(),
                            DropdownButton<String>(
                              value: selected,
                              dropdownColor: const Color(0xFF252A30),
                              style: const TextStyle(
                                color: Color(0xFFF4F4F5),
                                fontSize: 12,
                              ),
                              underline: const SizedBox.shrink(),
                              items: categoryNames
                                  .map(
                                    (name) => DropdownMenuItem(
                                      value: name,
                                      child: Text(name),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value == null) return;
                                setDialogState(() => rowCategories[y] = value);
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(height: 20, color: Color(0xFF2C2C32)),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: newCategoryCtrl,
                            style: const TextStyle(
                              color: Color(0xFFF4F4F5),
                              fontSize: 12,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'New category (Gold, Platinum…)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: addingCategory
                              ? null
                              : () async {
                                  final name = newCategoryCtrl.text.trim();
                                  if (name.isEmpty) {
                                    setDialogState(
                                      () => categoryError =
                                          'Enter a category name.',
                                    );
                                    return;
                                  }
                                  setDialogState(() {
                                    addingCategory = true;
                                    categoryError = '';
                                  });
                                  try {
                                    await Api.createCategory(
                                      widget.token,
                                      name,
                                    );
                                    if (!categoryNames.any(
                                      (existing) =>
                                          existing.toLowerCase() ==
                                          name.toLowerCase(),
                                    )) {
                                      categoryNames = [...categoryNames, name];
                                    }
                                    newCategoryCtrl.clear();
                                    if (!ctx.mounted) return;
                                    setDialogState(
                                      () => addingCategory = false,
                                    );
                                  } catch (_) {
                                    if (!ctx.mounted) return;
                                    setDialogState(() {
                                      addingCategory = false;
                                      categoryError =
                                          'Could not add that category.';
                                    });
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFC8FF1F),
                            foregroundColor: const Color(0xFF171B1F),
                          ),
                          child: Text(addingCategory ? 'Adding…' : 'Add'),
                        ),
                      ],
                    ),
                    if (categoryError.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          categoryError,
                          style: const TextStyle(
                            color: Color(0xFFF08A80),
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, null),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pop(ctx, Map<int, String>.from(rowCategories)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC8FF1F),
                  foregroundColor: const Color(0xFF171B1F),
                ),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
    newCategoryCtrl.dispose();
    return result;
  }

  void _applyImportedLayout(
    SeatMapDetection detection,
    Map<int, String> rowCategories,
  ) {
    for (var y = 0; y < detection.grid.length; y++) {
      final category = rowCategories[y] ?? '';
      for (final cell in detection.grid[y]) {
        final type = cell['type']?.toString();
        if (type == null || type == 'empty' || type == 'gap') continue;
        cell['category_name'] = category;
        cell['type'] = _typeForCategory(category);
      }
    }
    setState(() {
      _grid = detection.grid;
      _rows = detection.rows;
      _cols = detection.cols;
      _rowsCtrl.text = _rows.toString();
      _colsCtrl.text = _cols.toString();
      _useRowLetters = true;
      _numberingMode = 'compact';
      _numberingDir = 'ltr';
      _rowLabelCtrls.clear();
      for (var y = 0; y < _grid.length; y++) {
        _rowLabelCtrls[y] = TextEditingController(text: _rowLabel(y));
        _renumberRow(y);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fitToWidth();
    });
    AppToast.show(
      context,
      '${detection.seatCount} seats imported. Review the grid, then save.',
      type: AppToastType.success,
    );
  }

  void _setZoom(double value) {
    setState(() => _zoom = value.clamp(0.08, 1.4).toDouble());
  }

  void _fitToWidth() {
    if (!mounted || _grid.isEmpty || _grid[0].isEmpty) return;
    final cols = _grid[0].length;
    final width = MediaQuery.of(context).size.width;
    final available = width - 86; // screen padding + row letters
    final fit = available / (cols * 44.0);
    setState(() => _zoom = fit.clamp(0.08, 1.0).toDouble());
  }

  Widget _legend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            border: Border.all(color: Colors.white54),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }

  Color _colorForCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('platinum')) return const Color(0xFFBFC4D4);
    if (lower.contains('gold')) return const Color(0xFFE0A33A);
    if (lower.contains('reclin')) return const Color(0xFF6FBF8B);
    if (lower.contains('wheel') ||
        lower.contains('handicap') ||
        lower.contains('access')) {
      return const Color(0xFF5B8DEF);
    }
    if (lower.contains('premium') || lower.contains('royal')) {
      return const Color(0xFFD99A3D);
    }
    if (lower.contains('prime') || lower.contains('balcony')) {
      return const Color(0xFF4FA3C7);
    }
    if (lower.contains('classic') || lower.contains('standard')) {
      return const Color(0xFF4FA3C7);
    }
    const palette = [
      Color(0xFF4FA3C7),
      Color(0xFF6FBF8B),
      Color(0xFFE0A33A),
      Color(0xFFB77FD4),
      Color(0xFFE06D6D),
      Color(0xFF5B8DEF),
      Color(0xFFD4B483),
    ];
    return palette[name.hashCode.abs() % palette.length];
  }

  Color _colorForCell(Map<String, dynamic> cell) {
    final category = (cell['category_name'] ?? '').toString().trim();
    if (category.isNotEmpty) return _colorForCategory(category);
    return _colorFor((cell['type'] ?? 'standard').toString());
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'premium':
        return const Color(0xFFE2A93B);
      case 'recliner':
        return const Color(0xFF6FBF8B);
      case 'wheelchair':
        return const Color(0xFF5B8DEF);
      case 'gap':
        return Colors.transparent;
      case 'disabled':
        return const Color(0xFF8E8E96);
      case 'empty':
        return Colors.transparent;
      default:
        return const Color(0xFF4FA3C7);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _view != 'builder',
      onPopInvoked: (didPop) {
        if (didPop) return;
        setState(() {
          if (_view == 'builder') _view = 'auditoriums';
        });
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF1E2227),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _view == 'theaters'
                  ? _theaterListWidgets()
                  : _view == 'auditoriums'
                  ? _auditoriumListWidgets()
                  : _builderWidgets(),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _theaterListWidgets() {
    return [
      // Search + Add
      Row(
        children: [
          Expanded(
            child: TextField(
              style: const TextStyle(fontSize: 12, color: Color(0xFFF4F4F5)),
              decoration: InputDecoration(
                hintText: 'Search by theater or location...',
                hintStyle: const TextStyle(
                  color: Color(0xFF71717A),
                  fontSize: 12,
                ),
                prefixIcon: const Icon(
                  TablerIcons.search,
                  size: 16,
                  color: Color(0xFF71717A),
                ),
                filled: true,
                fillColor: const Color(0xFF262C33),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2C2C32)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2C2C32)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFC8FF1F)),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            onPressed: _addTheatre,
            icon: const Icon(TablerIcons.plus, size: 16),
            label: const Text(
              'Add',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC8FF1F),
              foregroundColor: const Color(0xFF171B1F),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_loadingTheatres)
        SkeletonPulse(
          child: Column(
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF222226),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF2C2C32)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 148, height: 14),
                            SizedBox(height: 7),
                            SkeletonBox(width: 104, height: 10),
                          ],
                        ),
                      ),
                      SizedBox(width: 12),
                      SkeletonCircle(size: 22),
                      SizedBox(width: 8),
                      SkeletonCircle(size: 22),
                    ],
                  ),
                ),
            ],
          ),
        )
      else if (_theatres.isEmpty)
        const Text(
          'No theaters yet',
          style: TextStyle(color: Color(0xFFA1A1AA)),
        ),
      if (!_loadingTheatres)
        ..._theatres.map((t) {
          return InkWell(
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SeatBuilderScreen(
                    token: widget.token,
                    initialTheatreId: t['id'],
                  ),
                ),
              );
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF222226),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF2C2C32)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t['name'] ?? '',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFF4F4F5),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t['address'] ?? '',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFA1A1AA),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      TablerIcons.edit,
                      size: 16,
                      color: Color(0xFFA1A1AA),
                    ),
                    onPressed: () => _editTheatre(t),
                  ),
                  IconButton(
                    icon: const Icon(
                      TablerIcons.trash,
                      size: 16,
                      color: Color(0xFFA1A1AA),
                    ),
                    onPressed: () => _deleteTheatre(t),
                  ),
                ],
              ),
            ),
          );
        }),
    ];
  }

  List<Widget> _auditoriumListWidgets() {
    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Auditoriums',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          ElevatedButton.icon(
            onPressed: _addAuditorium,
            icon: const Icon(TablerIcons.plus),
            label: const Text('Add'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (_loadingAuditoriums)
        SkeletonPulse(
          child: Column(
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF222226),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF2C2C32)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 140, height: 12),
                      SizedBox(height: 7),
                      SkeletonBox(width: 92, height: 9),
                    ],
                  ),
                ),
            ],
          ),
        )
      else if (_auditoriums.isEmpty)
        const Text('No auditoriums yet'),
      if (!_loadingAuditoriums)
        ..._auditoriums.map((a) {
          return Card(
            child: ListTile(
              title: Text(a['name'] ?? ''),
              subtitle: Text(
                a['active_version'] != null
                    ? 'Layout v${a['active_version']} - ${a['seat_count']} seats'
                    : 'No layout yet',
              ),
              onTap: () async {
                setState(() {
                  _auditoriumId = a['id'];
                  _grid = [];
                  _view = 'builder';
                });
                await _loadLayout();
              },
            ),
          );
        }),
    ];
  }

  Future<void> _addAuditorium() async {
    if (_theatreId == null) {
      if (mounted) {
        AppToast.show(
          context,
          'Pick a theatre first.',
          type: AppToastType.error,
        );
      }
      return;
    }
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Auditorium'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final name = ctrl.text.trim();
    if (name.isEmpty) {
      if (mounted) {
        AppToast.show(
          context,
          'Enter a screen name.',
          type: AppToastType.error,
        );
      }
      return;
    }

    try {
      await Api.createAuditorium(widget.token, _theatreId!, name);
      await _loadAuditoriums();
      if (!mounted) return;
      // Select the new screen so the builder opens straight into it.
      final match = _auditoriums.where(
        (a) => a is Map && a['name']?.toString() == name,
      );
      if (match.isNotEmpty) {
        setState(() {
          _auditoriumId = match.last['id']?.toString();
          _view = 'auditoriums';
        });
      }
      if (mounted) {
        AppToast.show(
          context,
          'Screen "$name" added.',
          type: AppToastType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        final detail = e.toString().replaceFirst('Exception: ', '');
        AppToast.show(
          context,
          'Could not add screen. ${detail.length > 140 ? '${detail.substring(0, 140)}…' : detail}',
          type: AppToastType.error,
        );
      }
    }
  }

  List<Widget> _builderWidgets() {
    return [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF222226),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF2C2C32)),
        ),
        child: Row(
          children: [
            const Icon(
              TablerIcons.photoPlus,
              size: 20,
              color: Color(0xFFC8FF1F),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Build from a seat-map image',
                    style: TextStyle(
                      color: Color(0xFFF4F4F5),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Upload the chart. Seats, rows, aisles and colours are detected, then you can edit them.',
                    style: TextStyle(
                      color: Color(0xFFA1A1AA),
                      fontSize: 10,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              onPressed: _importing ? null : _importSeatMap,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC8FF1F),
                foregroundColor: const Color(0xFF171B1F),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
              child: Text(
                _importing ? 'Reading…' : 'Import',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
      if (_importing)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: LinearProgressIndicator(
            minHeight: 2,
            color: Color(0xFFC8FF1F),
            backgroundColor: Color(0xFF2C2C32),
          ),
        ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _rowsCtrl,
              decoration: const InputDecoration(labelText: 'Rows'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _colsCtrl,
              decoration: const InputDecoration(labelText: 'Cols'),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: _buildGrid, child: const Text('Build')),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _paintTool,
              decoration: const InputDecoration(labelText: 'Paint'),
              items: [
                'cycle',
                ..._seatTypes,
              ].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _paintTool = v ?? 'cycle'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _numberingMode,
              decoration: const InputDecoration(labelText: 'Numbering'),
              items: const [
                DropdownMenuItem(value: 'compact', child: Text('Compact')),
                DropdownMenuItem(value: 'fixed', child: Text('Fixed')),
              ],
              onChanged: (v) {
                setState(() => _numberingMode = v ?? 'compact');
                _rebuildNumbers();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _numberingDir,
              decoration: const InputDecoration(labelText: 'Direction'),
              items: const [
                DropdownMenuItem(value: 'ltr', child: Text('L->R')),
                DropdownMenuItem(value: 'rtl', child: Text('R->L')),
              ],
              onChanged: (v) {
                setState(() => _numberingDir = v ?? 'ltr');
                _rebuildNumbers();
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Checkbox(
            value: _useRowLetters,
            onChanged: (v) {
              setState(() => _useRowLetters = v ?? false);
              _rebuildNumbers();
            },
          ),
          const Text('Row letters'),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _aisleColCtrl,
              decoration: const InputDecoration(labelText: 'Aisle col'),
            ),
          ),
          const SizedBox(width: 4),
          ElevatedButton(onPressed: _insertAisleCol, child: const Text('Ins')),
          const SizedBox(width: 4),
          ElevatedButton(onPressed: _removeAisleCol, child: const Text('Rem')),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _aisleRowCtrl,
              decoration: const InputDecoration(labelText: 'Aisle row'),
            ),
          ),
          const SizedBox(width: 4),
          ElevatedButton(onPressed: _insertAisleRow, child: const Text('Ins')),
          const SizedBox(width: 4),
          ElevatedButton(onPressed: _removeAisleRow, child: const Text('Rem')),
        ],
      ),
      const SizedBox(height: 8),
      ElevatedButton(onPressed: _save, child: const Text('Save Layout')),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          _legend('Standard', const Color(0xFF4FA3C7)),
          _legend('Premium', const Color(0xFFE2A93B)),
          _legend('Recliner', const Color(0xFF6FBF8B)),
          _legend('Wheelchair', const Color(0xFF5B8DEF)),
          _legend('Gap', Colors.transparent),
          _legend('Disabled', const Color(0xFF8E8E96)),
          _legend('Empty', Colors.transparent),
        ],
      ),
      const SizedBox(height: 12),
      if (!_loadingLayout && _grid.isNotEmpty)
        Row(
          children: [
            const Text(
              'Zoom',
              style: TextStyle(fontSize: 11, color: Color(0xFFA1A1AA)),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _setZoom(_zoom - 0.1),
              icon: const Icon(Icons.remove, size: 18),
            ),
            Expanded(
              child: Slider(
                value: _zoom,
                min: 0.08,
                max: 1.4,
                onChanged: _setZoom,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _setZoom(_zoom + 0.1),
              icon: const Icon(Icons.add, size: 18),
            ),
            SizedBox(
              width: 38,
              child: Text(
                '${(_zoom * 100).round()}%',
                style: const TextStyle(fontSize: 11, color: Color(0xFFF4F4F5)),
              ),
            ),
            TextButton(onPressed: _fitToWidth, child: const Text('Fit')),
          ],
        ),
      if (_loadingLayout)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: SeatSkeleton(rows: 6, seatsPerRow: 8)),
        )
      else if (_grid.isNotEmpty)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _grid.asMap().entries.map((entry) {
              final y = entry.key;
              final row = entry.value;
              final hasSeats = row.any(
                (cell) => cell['type'] != 'gap' && cell['type'] != 'empty',
              );
              if (!hasSeats) {
                // Section break: keep the vertical gap, but no empty row boxes.
                return SizedBox(height: (18.0 * _zoom).clamp(4.0, 18.0));
              }
              final seatSize = 40.0 * _zoom;
              final seatGap = 4.0 * _zoom;
              final rowGap = (6.0 * _zoom).clamp(2.0, 6.0);
              final rowLabel = row.isNotEmpty
                  ? (row[0]['row_label'] ?? '').toString()
                  : '';
              return Padding(
                padding: EdgeInsets.only(bottom: rowGap),
                child: Row(
                  children: [
                    SizedBox(
                      width: _zoom < 0.6
                          ? (20.0 * _zoom).clamp(14.0, 30.0)
                          : 34,
                      child: _zoom < 0.6
                          ? Center(
                              child: Text(
                                rowLabel,
                                overflow: TextOverflow.clip,
                                style: TextStyle(
                                  color: const Color(0xFFC8FF1F),
                                  fontSize: (12.0 * _zoom).clamp(5.0, 12.0),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            )
                          : TextField(
                              controller: _rowLabelCtrls.putIfAbsent(
                                y,
                                () => TextEditingController(text: rowLabel),
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFC8FF1F),
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'A',
                                hintStyle: TextStyle(
                                  color: Color(0xFF71717A),
                                  fontSize: 13,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: Color(0xFFC8FF1F),
                                  ),
                                ),
                                contentPadding: EdgeInsets.zero,
                              ),
                              onChanged: (val) {
                                for (final cell in row) {
                                  if (cell['type'] == 'gap' ||
                                      cell['type'] == 'empty')
                                    continue;
                                  cell['row_label'] = val;
                                }
                                _renumberRow(y);
                                setState(() {});
                              },
                            ),
                    ),
                    SizedBox(width: _zoom < 0.6 ? 4 : 10),
                    Row(
                      children: row.asMap().entries.map((e) {
                        final x = e.key;
                        final cell = e.value;
                        if (cell['merged'] == true)
                          return const SizedBox.shrink();
                        final span = (cell['col_span'] ?? 1) as int;
                        final isSeat =
                            cell['type'] != 'gap' && cell['type'] != 'empty';
                        final seatColor = _colorForCell(cell);
                        final textColor =
                            ThemeData.estimateBrightnessForColor(seatColor) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black87;
                        return Padding(
                          padding: EdgeInsets.only(right: seatGap),
                          child: GestureDetector(
                            onTap: () => _onCellTap(x, y),
                            child: Container(
                              width: seatSize * span + seatGap * (span - 1),
                              height: seatSize,
                              alignment: Alignment.center,
                              decoration: isSeat
                                  ? BoxDecoration(
                                      color: seatColor,
                                      borderRadius: BorderRadius.circular(
                                        (8.0 * _zoom).clamp(2.0, 8.0),
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: seatColor.withValues(
                                            alpha: 0.22,
                                          ),
                                          blurRadius: (6.0 * _zoom).clamp(
                                            0.0,
                                            6.0,
                                          ),
                                          offset: Offset(
                                            0,
                                            (2.0 * _zoom).clamp(0.0, 2.0),
                                          ),
                                        ),
                                      ],
                                    )
                                  : null,
                              child: isSeat && _zoom >= 0.35
                                  ? Text(
                                      (cell['label'] ?? '').toString(),
                                      style: TextStyle(
                                        fontSize: (10.0 * _zoom).clamp(
                                          5.0,
                                          10.0,
                                        ),
                                        fontWeight: FontWeight.w600,
                                        color: textColor,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
    ];
  }

  void _onCellTap(int x, int y) {
    final cell = _grid[y][x];
    String next;
    if (_paintTool == 'cycle') {
      final idx = _seatTypes.indexOf(cell['type']);
      next = _seatTypes[(idx + 1) % _seatTypes.length];
    } else {
      next = _paintTool;
    }
    _applySeatType(cell, next, x, y);
    setState(() {});
  }

  void _rebuildNumbers() {
    for (int y = 0; y < _grid.length; y++) _renumberRow(y);
    setState(() {});
  }
}
