import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart' hide Thumb;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'common.dart';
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

class AdminOrders extends StatelessWidget {
  const AdminOrders({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: db.collection('orders').snapshots(),
      builder: (context, s) {
        if (s.hasError) return const Center(child: Text('Could not load orders'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = [...s.data!.docs]..sort((a, b) => ts(b).compareTo(ts(a)));
        final valid = docs.where((d) => (d.data() as Map<String, dynamic>)['status'] != 'Cancelled');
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
            if (docs.isEmpty) const Center(child: Text('No orders yet')),
            ...docs.map((d) {
              final o = d.data() as Map<String, dynamic>;
              final status = allStatuses.contains(o['status']) ? '${o['status']}' : 'Placed';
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
                    value: status,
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

class AdminProducts extends StatelessWidget {
  const AdminProducts({super.key});

  @override
  Widget build(BuildContext context) {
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
          final items = s.data!.docs.map(Product.fromDoc).toList()
            ..sort((a, b) => a.name.compareTo(b.name));
          if (items.isEmpty) return const Center(child: Text('No products yet'));
          return ListView.builder(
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
                    context, MaterialPageRoute(builder: (_) => ProductForm(p: p))),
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
                    if (ok == true) await db.collection('products').doc(p.id).delete();
                  },
                ),
              );
            },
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
              return Card(
                elevation: 0,
                color: cs.surfaceContainerLow,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: cs.primaryContainer,
                    child: Text(('${u['name'] ?? ''}'.isEmpty ? '?' : '${u['name']}'.substring(0, 1))
                        .toUpperCase()),
                  ),
                  title: Text('${u['name'] ?? ''}  ·  ID ${u['employeeId'] ?? ''}'),
                  subtitle: Text(
                      '${u['company'] ?? ''}\n${u['department'] ?? ''} / ${u['section'] ?? ''}\n${u['phone'] ?? ''}  ·  ${u['email'] ?? ''}'),
                  isThreeLine: true,
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
