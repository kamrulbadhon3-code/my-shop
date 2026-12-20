import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Thumb;

import 'common.dart';

// ---------- entry point (called from the Products tab) ----------

Future<void> startImport(BuildContext context) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ListTile(
            title: Text('Import products', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Columns needed: Product name, Pack size, Price'),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Choose a CSV file'),
            onTap: () => Navigator.pop(c, 'file'),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste),
            title: const Text('Paste the list (copied from Excel)'),
            onTap: () => Navigator.pop(c, 'paste'),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;

  String? text;
  if (choice == 'file') {
    final res = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final bytes = res?.files.single.bytes;
    if (bytes == null) return;
    text = utf8.decode(bytes, allowMalformed: true);
  } else {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Paste the list'),
        content: TextField(
          controller: ctl,
          maxLines: 8,
          decoration: const InputDecoration(
              hintText: 'Include the heading row (Product Full Name, Pack Size, Unit Price)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Next')),
        ],
      ),
    );
    if (ok != true) return;
    text = ctl.text;
  }
  if (!context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => ImportPage(text: text!)));
}

// ---------- parsing ----------

List<List<String>> parseTable(String raw) {
  final text = raw.replaceAll('\uFEFF', '').replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final first = text.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
  var d = ',';
  if (first.contains('\t')) {
    d = '\t';
  } else if (first.split(';').length > first.split(',').length) {
    d = ';';
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final f = StringBuffer();
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (q) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          f.write('"');
          i++;
        } else {
          q = false;
        }
      } else {
        f.write(ch);
      }
    } else if (ch == '"') {
      q = true;
    } else if (ch == d) {
      row.add(f.toString());
      f.clear();
    } else if (ch == '\n') {
      row.add(f.toString());
      f.clear();
      if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      f.write(ch);
    }
  }
  row.add(f.toString());
  if (row.any((c) => c.trim().isNotEmpty)) rows.add(row);
  return rows;
}

String _key(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0980-\u09FF]'), '');

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

int _col(List<String> h, List<String> names) => h.indexWhere((c) => names.contains(c));

class _Sz {
  final String label;
  double price;
  int? stock;
  _Sz(this.label, this.price, this.stock);
}

class _Grp {
  final String key;
  final String name;
  String category;
  double? discount;
  String desc;
  final List<_Sz> sizes = [];
  Product? existing;
  _Grp(this.key, this.name, this.category, this.discount, this.desc);
}

// ---------- preview + import page ----------

class ImportPage extends StatefulWidget {
  final String text;
  const ImportPage({super.key, required this.text});

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  final stockCtl = TextEditingController(text: '100');
  final catCtl = TextEditingController();
  final List<_Grp> groups = [];
  final Map<String, Product> existing = {};
  List<String> cats = [];
  String? error;
  int skipped = 0, merged = 0;
  bool hasCat = false;
  bool updateExisting = true, loading = true, busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _parse() {
    final rows = parseTable(widget.text);
    var hi = -1;
    List<String> h = [];
    int cName = -1, cSize = -1, cPrice = -1, cStock = -1, cCat = -1, cDisc = -1, cDesc = -1;
    for (var r = 0; r < rows.length && r < 12; r++) {
      final hh = rows[r].map((c) => _clean(c).toLowerCase().replaceAll('#', '')).toList();
      final n = _col(hh, ['product full name', 'product name', 'name', 'product', 'item', 'item name']);
      final p = _col(hh, ['unit price', 'price', 'mrp', 'rate', 'selling price']);
      if (n >= 0 && p >= 0) {
        hi = r;
        h = hh;
        cName = n;
        cPrice = p;
        break;
      }
    }
    if (hi < 0) {
      error =
          'Could not find the heading row. The first row must contain "Product Full Name" (or Product Name) and "Unit Price" (or Price). Pack Size is optional.';
      return;
    }
    cSize = _col(h, ['pack size', 'size', 'pack']);
    cStock = _col(h, ['stock', 'qty', 'quantity']);
    cCat = _col(h, ['category']);
    cDisc = _col(h, ['discount', 'discount %', 'discount%']);
    cDesc = _col(h, ['description', 'desc', 'details']);
    hasCat = cCat >= 0;

    final map = <String, _Grp>{};
    String at(List<String> r, int c) => (c >= 0 && c < r.length) ? _clean(r[c]) : '';
    for (var r = hi + 1; r < rows.length; r++) {
      final row = rows[r];
      final name = at(row, cName);
      final price = double.tryParse(at(row, cPrice).replaceAll(',', '').replaceAll('৳', ''));
      if (name.isEmpty || price == null) {
        skipped++;
        continue;
      }
      final k = _key(name);
      if (k.isEmpty) {
        skipped++;
        continue;
      }
      final g = map.putIfAbsent(
          k,
          () => _Grp(k, name, at(row, cCat),
              cDisc >= 0 ? double.tryParse(at(row, cDisc).replaceAll('%', '')) : null,
              at(row, cDesc)));
      final label = at(row, cSize);
      final stock = cStock >= 0 ? int.tryParse(at(row, cStock)) : null;
      final i = g.sizes.indexWhere((s) => s.label.toLowerCase() == label.toLowerCase());
      if (i >= 0) {
        g.sizes[i].price = price;
        merged++;
      } else {
        g.sizes.add(_Sz(label, price, stock));
      }
    }
    groups.addAll(map.values);
    if (groups.isEmpty) error = 'No valid product rows found.';
  }

  Future<void> _load() async {
    _parse();
    try {
      final ps = await db.collection('products').get();
      for (final d in ps.docs) {
        final p = Product.fromDoc(d);
        existing[_key(p.name)] = p;
      }
      final cs = await db.collection('categories').orderBy('name').get();
      cats = cs.docs.map((d) => '${d['name']}').toList();
    } catch (_) {}
    for (final g in groups) {
      g.existing = existing[g.key];
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _run() async {
    setState(() => busy = true);
    try {
      final defStock = int.tryParse(stockCtl.text.trim()) ?? 0;
      final chosen = _clean(catCtl.text);
      String catOf(_Grp g) => g.category.isNotEmpty ? g.category : chosen;

      var batch = db.batch();
      var n = 0;
      Future<void> flush([bool force = false]) async {
        if (n >= 400 || (force && n > 0)) {
          await batch.commit();
          batch = db.batch();
          n = 0;
        }
      }

      final have = cats.map((e) => e.toLowerCase()).toSet();
      final need = <String>{};
      for (final g in groups) {
        if (g.existing != null && !updateExisting) continue;
        final c = catOf(g);
        if (c.isNotEmpty) need.add(c);
      }
      for (final c in need) {
        if (!have.contains(c.toLowerCase())) {
          batch.set(db.collection('categories').doc(), {'name': c});
          n++;
          await flush();
        }
      }

      var done = 0;
      for (final g in groups) {
        final old = g.existing;
        if (old != null && !updateExisting) continue;
        final cat = catOf(g);
        final sizes = <Map<String, dynamic>>[];
        final stocks = <String, dynamic>{};
        var total = 0;
        var low = double.infinity;
        for (var i = 0; i < g.sizes.length; i++) {
          final s = g.sizes[i];
          int st;
          if (s.stock != null) {
            st = s.stock!;
          } else {
            final oi = old == null
                ? -1
                : old.sizes.indexWhere((e) => e.label.toLowerCase() == s.label.toLowerCase());
            st = oi >= 0 ? old!.sizes[oi].stock : defStock;
          }
          sizes.add({'label': s.label, 'price': s.price});
          stocks['s$i'] = st;
          total += st;
          if (s.price < low) low = s.price;
        }
        if (old == null) {
          batch.set(db.collection('products').doc(), {
            'name': g.name,
            'price': low,
            'discount': g.discount ?? 0,
            'stock': total,
            'sizes': sizes,
            'stocks': stocks,
            'desc': g.desc,
            'category': cat,
            'bg': '',
            'img': '',
            'img2': '',
          });
        } else {
          final upd = <String, dynamic>{
            'price': low,
            'stock': total,
            'sizes': sizes,
            'stocks': stocks,
          };
          if (cat.isNotEmpty) upd['category'] = cat;
          if (g.discount != null) upd['discount'] = g.discount;
          if (g.desc.isNotEmpty) upd['desc'] = g.desc;
          batch.update(db.collection('products').doc(old.id), upd);
        }
        n++;
        done++;
        await flush();
      }
      await flush(true);
      if (mounted) {
        snack(context, '$done products imported');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, 'Import failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (loading) {
      return Scaffold(
          appBar: AppBar(title: const Text('Import products')),
          body: const Center(child: CircularProgressIndicator()));
    }
    if (error != null) {
      return Scaffold(
          appBar: AppBar(title: const Text('Import products')),
          body: Center(
              child: Padding(padding: const EdgeInsets.all(24), child: Text(error!))));
    }
    final newCount = groups.where((g) => g.existing == null).length;
    final updCount = groups.length - newCount;
    final sizeCount = groups.fold<int>(0, (s, g) => s + g.sizes.length);
    final todo = updateExisting ? groups.length : newCount;
    return Scaffold(
      appBar: AppBar(title: const Text('Import products')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: cs.primaryContainer, borderRadius: BorderRadius.circular(16)),
            child: Text(
                '${groups.length} products ($sizeCount sizes): $newCount new, $updCount already in the app'
                '${skipped > 0 ? '\n$skipped rows skipped (no name or price)' : ''}'
                '${merged > 0 ? '\n$merged repeated sizes merged' : ''}',
                style: TextStyle(color: cs.onPrimaryContainer)),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: stockCtl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Stock for every new size',
                helperText: 'Set this so customers can order. You can edit each product later.'),
          ),
          if (!hasCat) ...[
            const SizedBox(height: 12),
            TextField(
              controller: catCtl,
              decoration: InputDecoration(
                  labelText: 'Category for all (optional)',
                  helperText: cats.isEmpty
                      ? 'It will be created if it does not exist'
                      : 'Existing: ${cats.join(', ')}'),
            ),
          ],
          if (updCount > 0)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Update products already in the app'),
              subtitle: const Text('Prices and sizes change. Photos, stock of existing sizes and colors stay.'),
              value: updateExisting,
              onChanged: (v) => setState(() => updateExisting = v),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: busy || todo == 0 ? null : _run,
            child: busy
                ? const SizedBox(
                    height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text('Import $todo products'),
          ),
          const SizedBox(height: 16),
          const Text('Preview', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          ...groups.map((g) => Card(
                elevation: 0,
                color: cs.surfaceContainerLow,
                child: ListTile(
                  title: Text(g.name),
                  subtitle: Text(g.sizes
                      .map((s) => '${s.label.isEmpty ? 'Single' : s.label} ${tk(s.price)}')
                      .join('  ·  ')),
                  trailing: Chip(
                      label: Text(g.existing == null ? 'New' : 'Update'),
                      visualDensity: VisualDensity.compact),
                ),
              )),
        ],
      ),
    );
  }
}
