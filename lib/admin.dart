import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Thumb;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import 'common.dart';
import 'import.dart';
import 'shop.dart';

const presetColors = [
  '0F6E56', '1D9E75', '378ADD', '7F77DD', 'D4537E', 'D85A30',
  'EF9F27', 'E24B4A', 'FAEEDA', 'E1F5EE', 'E6F1FB', 'FBEAF0',
];

const allStatuses = [...orderStatuses, 'Cancelled'];

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin panel'),
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Orders'),
            Tab(text: 'Products'),
            Tab(text: 'Categories'),
            Tab(text: 'Branding'),
            Tab(text: 'Employees'),
          ]),
        ),
        body: const TabBarView(
            children: [
          AdminOrders(),
          AdminProducts(),
          AdminCategories(),
          AdminBranding(),
          AdminEmployees()
        ]),
      ),
    );
  }
}

class ColorField extends StatefulWidget {
  final TextEditingController ctl;
  final String label;
  final VoidCallback? onChanged;
  const ColorField({super.key, required this.ctl, required this.label, this.onChanged});

  @override
  State<ColorField> createState() => _ColorFieldState();
}

class _ColorFieldState extends State<ColorField> {
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cur = widget.ctl.text.replaceAll('#', '').toUpperCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: presetColors.map((h) {
            final on = cur == h;
            return GestureDetector(
              onTap: () {
                widget.ctl.text = h;
                setState(() {});
                widget.onChanged?.call();
              },
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: hexColor(h),
                  shape: BoxShape.circle,
                  border: Border.all(
                      width: on ? 3 : 1, color: on ? cs.onSurface : cs.outlineVariant),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: widget.ctl,
          decoration: const InputDecoration(labelText: 'Hex code', prefixText: '#'),
          onChanged: (_) {
            setState(() {});
            widget.onChanged?.call();
          },
        ),
      ],
    );
  }
}

Future<String?> pickImage(double maxSize) async {
  final x = await ImagePicker()
      .pickImage(source: ImageSource.gallery, maxWidth: maxSize, maxHeight: maxSize, imageQuality: 70);
  if (x == null) return null;
  return base64Encode(await x.readAsBytes());
}

// ---------------- Orders ----------------

String _two(int n) => n.toString().padLeft(2, '0');

String _csvCell(String c) => '"${c.replaceAll('"', '""')}"';

// keeps leading zeros (phone, employee id) when opened in Excel
String _text(String v) => '="$v"';

Future<void> exportOrders(BuildContext context, List<QueryDocumentSnapshot> docs) async {
  try {
    final rows = <List<String>>[
      [
        'Order ID', 'Date', 'Time', 'Customer', 'Employee ID', 'Company', 'Department',
        'Section', 'Mobile', 'Email', 'Address', 'Items', 'Total qty', 'Subtotal',
        'Delivery', 'Total', 'Payment', 'Status'
      ]
    ];
    for (final d in docs) {
      final o = d.data() as Map<String, dynamic>;
      final items =
          (o['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final dt = ts(d).toDate();
      final qty = items.fold<int>(0, (s, i) => s + (i['qty'] as num).toInt());
      rows.add([
        d.id.substring(0, 6).toUpperCase(),
        '${dt.year}-${_two(dt.month)}-${_two(dt.day)}',
        '${_two(dt.hour)}:${_two(dt.minute)}',
        '${o['userName'] ?? ''}',
        _text('${o['employeeId'] ?? ''}'),
        '${o['company'] ?? ''}',
        '${o['department'] ?? ''}',
        '${o['section'] ?? ''}',
        _text('${o['phone'] ?? ''}'),
        '${o['email'] ?? ''}',
        '${o['address'] ?? ''}',
        items.map((i) => '${i['qty']} x ${i['name']}').join('; '),
        '$qty',
        _num((o['subtotal'] as num).toDouble()),
        _num((o['delivery'] as num).toDouble()),
        _num((o['total'] as num).toDouble()),
        '${o['payment'] ?? ''}',
        '${o['status'] ?? ''}',
      ]);
    }
    final csv = rows.map((r) => r.map(_csvCell).join(',')).join('\r\n');
    final dir = await getTemporaryDirectory();
    final n = DateTime.now();
    final file = File(
        '${dir.path}/orders_${n.year}${_two(n.month)}${_two(n.day)}_${_two(n.hour)}${_two(n.minute)}.csv');
    await file.writeAsString('\uFEFF$csv');
    await Share.shareXFiles([XFile(file.path, mimeType: 'text/csv')], subject: 'Orders');
  } catch (e) {
    if (context.mounted) snack(context, 'Could not export: $e');
  }
}

class AdminOrders extends StatefulWidget {
  const AdminOrders({super.key});

  @override
  State<AdminOrders> createState() => _AdminOrdersState();
}

class _AdminOrdersState extends State<AdminOrders> {
  String period = 'All';
  String status = 'All';

  DateTime? get _from {
    final now = DateTime.now();
    switch (period) {
      case 'Today':
        return DateTime(now.year, now.month, now.day);
      case '7 days':
        return now.subtract(const Duration(days: 7));
      case '30 days':
        return now.subtract(const Duration(days: 30));
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: db.collection('orders').snapshots(),
      builder: (context, s) {
        if (s.hasError) return const Center(child: Text('Could not load orders'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final all = [...s.data!.docs]..sort((a, b) => ts(b).compareTo(ts(a)));
        final from = _from;
        final docs = all.where((d) {
          final o = d.data() as Map<String, dynamic>;
          if (status != 'All' && o['status'] != status) return false;
          if (from != null && !ts(d).toDate().isAfter(from)) return false;
          return true;
        }).toList();
        final valid =
            docs.where((d) => (d.data() as Map<String, dynamic>)['status'] != 'Cancelled');
        final revenue = valid.fold<double>(
            0, (t, d) => t + ((d.data() as Map<String, dynamic>)['total'] as num).toDouble());
        final pending =
            docs.where((d) => (d.data() as Map<String, dynamic>)['status'] == 'Placed').length;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(child: _Stat('Orders', '${docs.length}')),
                const SizedBox(width: 8),
                Expanded(child: _Stat('New', '$pending')),
                const SizedBox(width: 8),
                Expanded(child: _Stat('Revenue', tk(revenue))),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final p in ['All', 'Today', '7 days', '30 days'])
                  ChoiceChip(
                    label: Text(p),
                    selected: period == p,
                    onSelected: (_) => setState(() => period = p),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                for (final st in ['All', ...allStatuses])
                  ChoiceChip(
                    label: Text(st),
                    selected: status == st,
                    onSelected: (_) => setState(() => status = st),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: docs.isEmpty ? null : () => exportOrders(context, docs),
              icon: const Icon(Icons.download_outlined),
              label: Text('Export to Excel (${docs.length} orders)'),
            ),
            const SizedBox(height: 12),
            if (docs.isEmpty) const Center(child: Text('No orders found')),
            ...docs.map((d) {
              final o = d.data() as Map<String, dynamic>;
              final st = allStatuses.contains(o['status']) ? '${o['status']}' : 'Placed';
              return Card(
                elevation: 0,
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: ListTile(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => BillPage(id: d.id, o: o))),
                  title: Text(
                      '#${d.id.substring(0, 6).toUpperCase()} · ${o['userName'] ?? ''}'),
                  subtitle: Text(
                      '${tk(o['total'] as num)} · ${o['payment']}\n${o['phone']} · ${o['employeeId'] ?? ''}'),
                  isThreeLine: true,
                  trailing: DropdownButton<String>(
                    value: st,
                    isDense: true,
                    underline: const SizedBox(),
                    items: allStatuses
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) => d.reference.update({'status': v}),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  const _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: cs.primaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: cs.onPrimaryContainer)),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(value,
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700, color: cs.onPrimaryContainer)),
          ),
        ],
      ),
    );
  }
}

// ---------------- Products ----------------

class AdminProducts extends StatefulWidget {
  const AdminProducts({super.key});

  @override
  State<AdminProducts> createState() => _AdminProductsState();
}

class _AdminProductsState extends State<AdminProducts> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const ProductForm())),
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('products').snapshots(),
        builder: (context, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final all = s.data!.docs.map(Product.fromDoc).toList()
            ..sort((a, b) => a.name.compareTo(b.name));
          final items = all.where((p) {
            final text = '${p.name} ${p.category} ${p.sizes.map((e) => e.label).join(' ')}'
                .toLowerCase();
            return text.contains(q);
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: TextField(
                  decoration: const InputDecoration(
                      hintText: 'Search product, category or size',
                      prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => setState(() => q = v.toLowerCase().trim()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${items.length} of ${all.length} products',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    ),
                    TextButton.icon(
                      onPressed: () => startImport(context),
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Import list'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('No products found'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final p = items[i];
                          return ListTile(
                            leading: Thumb(p: p, size: 48),
                            title: Text(p.name),
                            subtitle: Text(
                                '${p.category.isEmpty ? 'No category' : p.category} · ${p.multi ? 'from ' : ''}${tk(p.finalPrice)} · stock ${p.stock}'),
                            onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => ProductForm(p: p))),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Delete product?'),
                                    content: Text('"${p.name}" will be removed.'),
                                    actions: [
                                      TextButton(
                                          onPressed: () => Navigator.pop(c, false),
                                          child: const Text('Cancel')),
                                      TextButton(
                                          onPressed: () => Navigator.pop(c, true),
                                          child: const Text('Delete')),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await db.collection('products').doc(p.id).delete();
                                }
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ProductForm extends StatefulWidget {
  final Product? p;
  const ProductForm({super.key, this.p});

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _SizeRow {
  final TextEditingController label, price, stock;
  _SizeRow(String l, String p, String s)
      : label = TextEditingController(text: l),
        price = TextEditingController(text: p),
        stock = TextEditingController(text: s);
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

class _ProductFormState extends State<ProductForm> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.p?.name ?? '');
  late final disc = TextEditingController(
      text: widget.p == null ? '0' : widget.p!.discount.toStringAsFixed(0));
  late final desc = TextEditingController(text: widget.p?.desc ?? '');
  late final bg = TextEditingController(text: widget.p?.bg ?? 'E1F5EE');
  late String cat = widget.p?.category ?? '';
  late String img = widget.p?.img ?? '';
  late String img2 = widget.p?.img2 ?? '';
  final List<_SizeRow> rows = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.p;
    if (p == null) {
      rows.add(_SizeRow('', '', '0'));
    } else {
      for (final s in p.sizes) {
        rows.add(_SizeRow(s.label, _num(s.price), '${s.stock}'));
      }
    }
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    final sizes = <Map<String, dynamic>>[];
    final stocks = <String, dynamic>{};
    var total = 0;
    var low = double.infinity;
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final pr = double.parse(r.price.text.trim());
      final st = int.tryParse(r.stock.text.trim()) ?? 0;
      sizes.add({'label': r.label.text.trim(), 'price': pr});
      stocks['s$i'] = st;
      total += st;
      if (pr < low) low = pr;
    }
    final data = {
      'name': name.text.trim(),
      'price': low,
      'discount': double.tryParse(disc.text.trim()) ?? 0,
      'stock': total,
      'sizes': sizes,
      'stocks': stocks,
      'desc': desc.text.trim(),
      'category': cat,
      'bg': bg.text.replaceAll('#', '').trim(),
      'img': img,
      'img2': img2,
    };
    try {
      if (widget.p == null) {
        await db.collection('products').add(data);
      } else {
        await db.collection('products').doc(widget.p!.id).update(data);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => busy = false);
      snack(context, 'Could not save. Check your internet and try again.');
    }
  }

  Widget _slot(String label, String data, void Function(String) set) {
    final cs = Theme.of(context).colorScheme;
    final bytes = decodeImg(data);
    return Expanded(
      child: Column(
        children: [
          GestureDetector(
            onTap: () async {
              final b = await pickImage(600);
              if (b != null) setState(() => set(b));
            },
            child: Container(
              height: 140,
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: hexColor(bg.text, cs.primaryContainer),
                borderRadius: BorderRadius.circular(16),
              ),
              child: bytes != null
                  ? Image.memory(bytes, fit: BoxFit.cover)
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined, size: 32, color: cs.primary),
                        const SizedBox(height: 4),
                        Text(label),
                      ],
                    ),
            ),
          ),
          if (bytes != null)
            TextButton(
                onPressed: () => setState(() => set('')), child: const Text('Remove')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.p == null ? 'Add product' : 'Edit product')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _slot('Photo 1', img, (v) => img = v),
                const SizedBox(width: 12),
                _slot('Photo 2', img2, (v) => img2 = v),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Product name'),
                validator: req),
            const SizedBox(height: 16),
            const Text('Sizes and prices', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('One row is enough for a product with a single price. Add more rows for different sizes.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            for (var i = 0; i < rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: rows[i].label,
                        decoration: InputDecoration(
                            labelText: rows.length > 1 ? 'Size' : 'Size (optional)',
                            isDense: true),
                        validator: (v) =>
                            rows.length > 1 && (v ?? '').trim().isEmpty ? 'Size name' : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: rows[i].price,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Price ৳', isDense: true),
                        validator: (v) =>
                            double.tryParse((v ?? '').trim()) == null ? 'Number' : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: rows[i].stock,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Stock', isDense: true),
                      ),
                    ),
                    if (rows.length > 1)
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => rows.removeAt(i)),
                      ),
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => rows.add(_SizeRow('', '', '0'))),
                icon: const Icon(Icons.add),
                label: const Text('Add another size'),
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: disc,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Discount % (applies to all sizes)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: desc,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 16),
            const Text('Category', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            StreamBuilder<QuerySnapshot>(
              stream: db.collection('categories').orderBy('name').snapshots(),
              builder: (context, s) {
                final names = (s.data?.docs ?? []).map((d) => '${d['name']}').toList();
                if (names.isEmpty) {
                  return const Text('Add categories first in the Categories tab.');
                }
                return Wrap(
                  spacing: 8,
                  children: names
                      .map((n) => ChoiceChip(
                            label: Text(n),
                            selected: cat == n,
                            onSelected: (_) => setState(() => cat = n),
                          ))
                      .toList(),
                );
              },
            ),
            const SizedBox(height: 16),
            ColorField(ctl: bg, label: 'Product background color', onChanged: () => setState(() {})),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: busy ? null : save,
              child: busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save product'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Categories ----------------

class AdminCategories extends StatelessWidget {
  const AdminCategories({super.key});

  Future<void> _edit(BuildContext context, [QueryDocumentSnapshot? d]) async {
    final old = d == null ? '' : '${d['name']}';
    final ctl = TextEditingController(text: old);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(d == null ? 'New category' : 'Rename category'),
        content: TextField(controller: ctl, autofocus: true,
            decoration: const InputDecoration(labelText: 'Category name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    );
    final name = ctl.text.trim();
    if (ok != true || name.isEmpty || name == old) return;
    if (d == null) {
      await db.collection('categories').add({'name': name});
    } else {
      final batch = db.batch();
      batch.update(d.reference, {'name': name});
      final ps = await db.collection('products').where('category', isEqualTo: old).get();
      for (final p in ps.docs) {
        batch.update(p.reference, {'category': name});
      }
      await batch.commit();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: db.collection('categories').orderBy('name').snapshots(),
        builder: (context, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final docs = s.data!.docs;
          if (docs.isEmpty) return const Center(child: Text('No categories yet'));
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: docs
                .map((d) => ListTile(
                      leading: const Icon(Icons.category_outlined),
                      title: Text('${d['name']}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _edit(context, d)),
                          IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => d.reference.delete()),
                        ],
                      ),
                    ))
                .toList(),
          );
        },
      ),
    );
  }
}

// ---------------- Branding ----------------

class AdminBranding extends StatefulWidget {
  const AdminBranding({super.key});

  @override
  State<AdminBranding> createState() => _AdminBrandingState();
}

class _AdminBrandingState extends State<AdminBranding> {
  late final TextEditingController name;
  late final TextEditingController color;
  late final TextEditingController bkash;
  late String logo;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final st = context.read<AppSettings>();
    name = TextEditingController(text: st.name);
    color = TextEditingController(text: st.color);
    bkash = TextEditingController(text: st.bkash);
    logo = st.logo;
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      await db.doc('settings/app').set({
        'name': name.text.trim().isEmpty ? 'My Shop' : name.text.trim(),
        'color': color.text.replaceAll('#', '').trim(),
        'bkash': bkash.text.trim(),
        'logo': logo,
      }, SetOptions(merge: true));
      if (mounted) snack(context, 'Saved. The app updates for everyone.');
    } catch (_) {
      if (mounted) snack(context, 'Could not save. Try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            AppLogo(b64: logo, size: 72),
            const SizedBox(width: 16),
            Expanded(
              child: Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final b = await pickImage(256);
                      if (b != null) setState(() => logo = b);
                    },
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Change logo'),
                  ),
                  if (logo.isNotEmpty)
                    TextButton(onPressed: () => setState(() => logo = ''), child: const Text('Remove')),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'App name')),
        const SizedBox(height: 16),
        ColorField(ctl: color, label: 'Theme color'),
        const SizedBox(height: 16),
        TextField(
          controller: bkash,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'bKash number (shown at checkout)'),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy ? null : save,
          child: busy
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save branding'),
        ),
      ],
    );
  }
}

// ---------------- Employees ----------------

class AdminEmployees extends StatefulWidget {
  const AdminEmployees({super.key});

  @override
  State<AdminEmployees> createState() => _AdminEmployeesState();
}

class _AdminEmployeesState extends State<AdminEmployees> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<QuerySnapshot>(
      stream: db.collection('users').snapshots(),
      builder: (context, s) {
        if (s.hasError) return const Center(child: Text('Could not load employees'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = [...s.data!.docs]..sort((a, b) => ts(b).compareTo(ts(a)));
        final list = docs.where((d) {
          final u = d.data() as Map<String, dynamic>;
          final text = [
            u['name'], u['email'], u['phone'], u['employeeId'],
            u['section'], u['department'], u['company']
          ].join(' ').toLowerCase();
          return text.contains(q);
        }).toList();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              decoration: const InputDecoration(
                  hintText: 'Search name, ID, company...', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => q = v.toLowerCase().trim()),
            ),
            const SizedBox(height: 8),
            Text('${list.length} of ${docs.length} employees',
                style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            ...list.map((d) {
              final u = d.data() as Map<String, dynamic>;
              final blocked = u['disabled'] == true;
              return Card(
                elevation: 0,
                color: cs.surfaceContainerLow,
                child: ListTile(
                  leading: UserAvatar(
                      photo: '${u['photo'] ?? ''}', name: '${u['name'] ?? ''}'),
                  title: Text(
                      '${u['name'] ?? ''}  ·  ID ${u['employeeId'] ?? ''}${blocked ? '  (blocked)' : ''}'),
                  subtitle: Text(
                      '${u['company'] ?? ''}\n${u['department'] ?? ''} / ${u['section'] ?? ''}\n${u['phone'] ?? ''}  ·  ${u['email'] ?? ''}'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => EmployeeEdit(uid: d.id, u: u))),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class EmployeeEdit extends StatefulWidget {
  final String uid;
  final Map<String, dynamic> u;
  const EmployeeEdit({super.key, required this.uid, required this.u});

  @override
  State<EmployeeEdit> createState() => _EmployeeEditState();
}

class _EmployeeEditState extends State<EmployeeEdit> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: '${widget.u['name'] ?? ''}');
  late final phone = TextEditingController(text: '${widget.u['phone'] ?? ''}');
  late final emp = TextEditingController(text: '${widget.u['employeeId'] ?? ''}');
  late final company = TextEditingController(text: '${widget.u['company'] ?? ''}');
  late final dept = TextEditingController(text: '${widget.u['department'] ?? ''}');
  late final section = TextEditingController(text: '${widget.u['section'] ?? ''}');
  late bool blocked = widget.u['disabled'] == true;
  bool busy = false;

  String get email => '${widget.u['email'] ?? ''}';

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final np = normPhone(phone.text);
      final err = await changePhone(
          uid: widget.uid, email: email, oldP: '${widget.u['phone'] ?? ''}', newP: np);
      if (err != null) {
        if (mounted) {
          setState(() => busy = false);
          snack(context, err);
        }
        return;
      }
      await db.collection('users').doc(widget.uid).update({
        'name': name.text.trim(),
        'phone': np,
        'employeeId': emp.text.trim(),
        'company': company.text.trim(),
        'department': dept.text.trim(),
        'section': section.text.trim(),
      });
      if (mounted) {
        snack(context, 'Saved');
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, 'Could not save. Try again.');
      }
    }
  }

  Future<void> resetPassword() async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) snack(context, 'Password reset email sent to $email');
    } catch (_) {
      if (mounted) snack(context, 'Could not send the email.');
    }
  }

  Future<void> toggleBlock() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(blocked ? 'Unblock this employee?' : 'Block this employee?'),
        content: Text(blocked
            ? 'They will be able to use the app again.'
            : 'They will not be able to use the app until you unblock them.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(blocked ? 'Unblock' : 'Block')),
        ],
      ),
    );
    if (ok != true) return;
    await db.collection('users').doc(widget.uid).update({'disabled': !blocked});
    if (mounted) setState(() => blocked = !blocked);
  }

  Widget _f(TextEditingController c, String label, IconData icon,
      {TextInputType? type, String? Function(String?)? validator}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        validator: validator ?? req,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit employee')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
                child: UserAvatar(
                    photo: '${widget.u['photo'] ?? ''}',
                    name: '${widget.u['name'] ?? ''}',
                    radius: 40)),
            const SizedBox(height: 8),
            Center(child: Text(email, style: TextStyle(color: cs.onSurfaceVariant))),
            if (blocked)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                    child: Chip(
                        avatar: Icon(Icons.block, color: cs.error),
                        label: const Text('Blocked'))),
              ),
            const SizedBox(height: 16),
            _f(name, 'Employee name', Icons.person_outline),
            _f(emp, 'Employee ID', Icons.badge_outlined),
            _f(phone, 'Mobile no', Icons.phone_outlined,
                type: TextInputType.phone,
                validator: (v) =>
                    normPhone(v ?? '').length == 11 ? null : 'Enter an 11 digit mobile number'),
            _f(company, 'Company name', Icons.business_outlined),
            _f(dept, 'Department', Icons.account_tree_outlined),
            _f(section, 'Section', Icons.groups_outlined),
            FilledButton(
              onPressed: busy ? null : save,
              child: busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save changes'),
            ),
            const SizedBox(height: 20),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.lock_reset),
              title: const Text('Send password reset email'),
              subtitle: Text('The employee gets a link at $email to set a new password.'),
              onTap: resetPassword,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(blocked ? Icons.lock_open : Icons.block, color: cs.error),
              title: Text(blocked ? 'Unblock employee' : 'Block employee',
                  style: TextStyle(color: cs.error)),
              subtitle: const Text('A blocked employee cannot use the app.'),
              onTap: toggleBlock,
            ),
          ],
        ),
      ),
    );
  }
}
