import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart' hide Thumb;
import 'package:provider/provider.dart';

import 'admin.dart';
import 'common.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _me = userRef.snapshots();

  @override
  Widget build(BuildContext context) {
    final n = context.watch<Cart>().count;
    const pages = [HomePage(), WishlistPage(), CartPage(), OrdersPage(), ProfilePage()];
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _me,
      builder: (context, snap) {
        if (snap.data?.data()?['disabled'] == true) return const BlockedScreen();
        return Scaffold(
      body: SafeArea(child: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(
              icon: Icon(Icons.favorite_border),
              selectedIcon: Icon(Icons.favorite),
              label: 'Liked'),
          NavigationDestination(
              icon: Badge(
                  isLabelVisible: n > 0,
                  label: Text('$n'),
                  child: const Icon(Icons.shopping_cart_outlined)),
              selectedIcon: const Icon(Icons.shopping_cart),
              label: 'Cart'),
          const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Orders'),
          const NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile'),
        ],
      ),
    );
      },
    );
  }
}

class HeartButton extends StatelessWidget {
  final String pid;
  const HeartButton(this.pid, {super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: userRef.snapshots(),
      builder: (context, s) {
        final wish = List<String>.from(s.data?.data()?['wishlist'] ?? []);
        final on = wish.contains(pid);
        return IconButton(
          icon: Icon(on ? Icons.favorite : Icons.favorite_border,
              color: on ? Colors.red : null),
          onPressed: () => userRef.set({
            'wishlist': on
                ? FieldValue.arrayRemove([pid])
                : FieldValue.arrayUnion([pid])
          }, SetOptions(merge: true)),
        );
      },
    );
  }
}

class ProductGrid extends StatelessWidget {
  final List<Product> items;
  const ProductGrid(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Center(child: Text('No products found'));
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.72),
      itemCount: items.length,
      itemBuilder: (c, i) => ProductCard(items[i]),
    );
  }
}

class ProductCard extends StatelessWidget {
  final Product p;
  const ProductCard(this.p, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final img = decodeImg(p.img);
    return GestureDetector(
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => ProductPage(p))),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: hexColor(p.bg, cs.primaryContainer),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: img != null
                          ? Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true)
                          : Center(
                              child: Icon(Icons.shopping_basket, size: 40, color: cs.primary)),
                    ),
                  ),
                  Positioned(top: 0, right: 0, child: HeartButton(p.id)),
                  if (p.discount > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                            color: Colors.orange, borderRadius: BorderRadius.circular(8)),
                        child: Text('-${p.discount.toStringAsFixed(0)}%',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Text(p.multi ? 'from ${tk(p.finalPrice)}' : tk(p.finalPrice),
                          style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700)),
                      if (p.discount > 0 && !p.multi) ...[
                        const SizedBox(width: 6),
                        Text(tk(p.price),
                            style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough)),
                      ],
                    ],
                  ),
                ),
                IconButton.filled(
                  visualDensity: VisualDensity.compact,
                  onPressed: p.stock > 0
                      ? () {
                          if (p.multi) {
                            Navigator.push(context,
                                MaterialPageRoute(builder: (_) => ProductPage(p)));
                          } else {
                            context.read<Cart>().add(p, 0);
                            snack(context, 'Added to cart');
                          }
                        }
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (p.stock <= 0)
              Text('Out of stock', style: TextStyle(fontSize: 12, color: cs.error)),
          ],
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String q = '', cat = 'All';

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              AppLogo(b64: st.logo, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Text(st.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (isAdmin)
                IconButton(
                  tooltip: 'Admin panel',
                  icon: const Icon(Icons.admin_panel_settings_outlined),
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const AdminHome())),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            decoration: const InputDecoration(
                hintText: 'Search products', prefixIcon: Icon(Icons.search)),
            onChanged: (v) => setState(() => q = v.toLowerCase()),
          ),
        ),
        SizedBox(
          height: 52,
          child: StreamBuilder<QuerySnapshot>(
            stream: db.collection('categories').orderBy('name').snapshots(),
            builder: (context, s) {
              final names = ['All', ...?s.data?.docs.map((d) => '${d['name']}')];
              return ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: names
                    .map((n) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(n),
                            selected: cat == n,
                            onSelected: (_) => setState(() => cat = n),
                          ),
                        ))
                    .toList(),
              );
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: db.collection('products').snapshots(),
            builder: (context, s) {
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              final items = s.data!.docs
                  .map(Product.fromDoc)
                  .where((p) =>
                      (cat == 'All' || p.category == cat) &&
                      p.name.toLowerCase().contains(q))
                  .toList();
              return ProductGrid(items);
            },
          ),
        ),
      ],
    );
  }
}

class ProductPage extends StatefulWidget {
  final Product p;
  const ProductPage(this.p, {super.key});

  @override
  State<ProductPage> createState() => _ProductPageState();
}

class _ProductPageState extends State<ProductPage> {
  int qty = 1;
  int page = 0;
  late int sel = _firstAvailable();

  int _firstAvailable() {
    final i = widget.p.sizes.indexWhere((s) => s.stock > 0);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final cs = Theme.of(context).colorScheme;
    final pics = [decodeImg(p.img), decodeImg(p.img2)].where((b) => b != null).toList();
    final size = p.sizes[sel];
    final stock = size.stock;
    return Scaffold(
      appBar: AppBar(actions: [HeartButton(p.id)]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            height: 240,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: hexColor(p.bg, cs.primaryContainer),
              borderRadius: BorderRadius.circular(22),
            ),
            child: pics.isEmpty
                ? Center(child: Icon(Icons.shopping_basket, size: 80, color: cs.primary))
                : Stack(
                    children: [
                      PageView(
                        onPageChanged: (i) => setState(() => page = i),
                        children: [
                          for (final b in pics) Image.memory(b!, fit: BoxFit.cover),
                        ],
                      ),
                      if (pics.length > 1)
                        Positioned(
                          bottom: 10,
                          left: 0,
                          right: 0,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < pics.length; i++)
                                Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i == page ? cs.primary : cs.surface,
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(p.name,
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(tk(p.sizePrice(sel)),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: cs.primary, fontWeight: FontWeight.w700)),
                  if (p.discount > 0)
                    Text(tk(size.price),
                        style: TextStyle(
                            color: cs.onSurfaceVariant,
                            decoration: TextDecoration.lineThrough)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              if (p.category.isNotEmpty) Chip(label: Text(p.category)),
              Chip(label: Text(stock > 0 ? 'In stock: $stock' : 'Out of stock')),
            ],
          ),
          if (p.multi) ...[
            const SizedBox(height: 12),
            const Text('Size', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < p.sizes.length; i++)
                  ChoiceChip(
                    label: Text('${p.sizes[i].label} · ${tk(p.sizePrice(i))}'),
                    selected: sel == i,
                    onSelected: p.sizes[i].stock > 0
                        ? (_) => setState(() {
                              sel = i;
                              qty = 1;
                            })
                        : null,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(p.desc.isEmpty ? 'No description.' : p.desc),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                        onPressed: qty > 1 ? () => setState(() => qty--) : null,
                        icon: const Icon(Icons.remove)),
                    Text('$qty', style: const TextStyle(fontWeight: FontWeight.w600)),
                    IconButton(
                        onPressed: qty < stock ? () => setState(() => qty++) : null,
                        icon: const Icon(Icons.add)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: stock > 0
                      ? () {
                          context.read<Cart>().add(p, sel, qty);
                          snack(context, 'Added to cart');
                          Navigator.pop(context);
                        }
                      : null,
                  child: Text('Add to cart · ${tk(p.sizePrice(sel) * qty)}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class WishlistPage extends StatelessWidget {
  const WishlistPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text('Liked products',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ),
        Expanded(
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: userRef.snapshots(),
            builder: (context, us) {
              final ids = List<String>.from(us.data?.data()?['wishlist'] ?? []);
              return StreamBuilder<QuerySnapshot>(
                stream: db.collection('products').snapshots(),
                builder: (context, ps) {
                  final items = (ps.data?.docs ?? [])
                      .map(Product.fromDoc)
                      .where((p) => ids.contains(p.id))
                      .toList();
                  return ProductGrid(items);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final cs = Theme.of(context).colorScheme;
    if (cart.items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 56, color: cs.onSurfaceVariant),
            const SizedBox(height: 12),
            const Text('Your cart is empty',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('Add something from Home.', style: TextStyle(color: cs.onSurfaceVariant)),
          ],
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Your cart',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: cart.items.values.map((i) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Thumb(p: i.p, size: 52),
                title: Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(tk(i.price)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                        onPressed: () => cart.change(i, -1),
                        icon: const Icon(Icons.remove_circle_outline)),
                    Text('${i.qty}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    IconButton(
                        onPressed: () => cart.change(i, 1),
                        icon: const Icon(Icons.add_circle_outline)),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
          child: Column(
            children: [
              _kv('Subtotal', tk(cart.subtotal)),
              _kv('Delivery', tk(deliveryFee)),
              const Divider(),
              _kv('Total bill', tk(cart.subtotal + deliveryFee), bold: true),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const CheckoutPage())),
                child: const Text('Checkout'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Widget _kv(String k, String v, {bool bold = false}) {
  final s = TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w400, fontSize: bold ? 16 : 14);
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [Flexible(child: Text(k, style: s)), const SizedBox(width: 12), Flexible(child: Text(v, style: s, textAlign: TextAlign.right))],
    ),
  );
}

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final form = GlobalKey<FormState>();
  final phone = TextEditingController();
  final addr = TextEditingController();
  final holder = TextEditingController();
  final card = TextEditingController();
  final exp = TextEditingController();
  final cvv = TextEditingController();
  final trx = TextEditingController();
  String method = 'Cash on delivery';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    userRef.get().then((d) {
      final p = '${d.data()?['phone'] ?? ''}';
      if (mounted && phone.text.isEmpty) phone.text = p;
    });
  }

  Future<void> place() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    final cart = context.read<Cart>();
    final items = cart.items.values.toList();
    final total = cart.subtotal + deliveryFee;
    var pay = method;
    if (method == 'Bank card') {
      final n = card.text.replaceAll(' ', '');
      pay = 'Bank card (**** ${n.substring(n.length - 4)})';
    } else if (method == 'bKash') {
      pay = 'bKash (TrxID ${trx.text.trim()})';
    }
    try {
      final u = (await userRef.get()).data() ?? {};
      final ref = db.collection('orders').doc();
      final data = <String, dynamic>{
        'userId': me!.uid,
        'userName': '${u['name'] ?? ''}',
        'email': me!.email ?? '',
        'employeeId': '${u['employeeId'] ?? ''}',
        'section': '${u['section'] ?? ''}',
        'department': '${u['department'] ?? ''}',
        'company': '${u['company'] ?? ''}',
        'phone': phone.text.trim(),
        'address': addr.text.trim(),
        'items': items
            .map((i) => {
                  'id': i.p.id,
                  'name': i.title,
                  'size': i.p.sizes[i.idx].label,
                  'price': i.price,
                  'qty': i.qty
                })
            .toList(),
        'subtotal': cart.subtotal,
        'delivery': deliveryFee,
        'total': total,
        'payment': pay,
        'status': 'Placed',
        'createdAt': Timestamp.now(),
      };
      final batch = db.batch();
      batch.set(ref, data);
      final totals = <String, int>{};
      final sizeQ = <String, Map<String, int>>{};
      final legacy = <String, bool>{};
      for (final i in items) {
        totals[i.p.id] = (totals[i.p.id] ?? 0) + i.qty;
        legacy[i.p.id] = i.p.legacy;
        final m = sizeQ.putIfAbsent(i.p.id, () => <String, int>{});
        m['s${i.idx}'] = (m['s${i.idx}'] ?? 0) + i.qty;
      }
      for (final id in totals.keys) {
        final u = <String, dynamic>{'stock': FieldValue.increment(-totals[id]!)};
        if (legacy[id] != true) {
          sizeQ[id]!.forEach((k, v) => u['stocks.$k'] = FieldValue.increment(-v));
        }
        batch.update(db.collection('products').doc(id), u);
      }
      await batch.commit();
      cart.clear();
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) => BillPage(id: ref.id, o: data, fresh: true)));
    } catch (_) {
      if (!mounted) return;
      setState(() => busy = false);
      snack(context, 'Could not place the order. Check your internet and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final st = context.watch<AppSettings>();
    final cs = Theme.of(context).colorScheme;
    final total = cart.subtotal + deliveryFee;
    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Delivery', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextFormField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                  labelText: 'Phone number', prefixIcon: Icon(Icons.phone_outlined)),
              validator: (v) => (v ?? '').trim().length >= 11 ? null : 'Enter a valid phone number',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: addr,
              maxLines: 2,
              decoration: const InputDecoration(
                  labelText: 'Delivery address', prefixIcon: Icon(Icons.location_on_outlined)),
              validator: req,
            ),
            const SizedBox(height: 20),
            const Text('Payment', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'Cash on delivery', label: Text('Cash')),
                ButtonSegment(value: 'bKash', label: Text('bKash')),
                ButtonSegment(value: 'Bank card', label: Text('Card')),
              ],
              selected: {method},
              onSelectionChanged: (s) => setState(() => method = s.first),
            ),
            const SizedBox(height: 12),
            if (method == 'Cash on delivery')
              Text('Pay ${tk(total)} in cash when the order arrives.',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            if (method == 'bKash') ...[
              Text(
                  st.bkash.isEmpty
                      ? 'Send ${tk(total)} by bKash, then enter the transaction ID.'
                      : 'Send ${tk(total)} to bKash ${st.bkash}, then enter the transaction ID.',
                  style: TextStyle(color: cs.onSurfaceVariant)),
              const SizedBox(height: 8),
              TextFormField(
                controller: trx,
                decoration: const InputDecoration(labelText: 'bKash transaction ID'),
                validator: (v) => method == 'bKash' ? req(v) : null,
              ),
            ],
            if (method == 'Bank card') ...[
              TextFormField(
                controller: card,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Card number', prefixIcon: Icon(Icons.credit_card)),
                validator: (v) {
                  if (method != 'Bank card') return null;
                  final n = (v ?? '').replaceAll(' ', '');
                  return RegExp(r'^\d{13,19}$').hasMatch(n) ? null : 'Enter a valid card number';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: holder,
                decoration: const InputDecoration(labelText: 'Name on card'),
                validator: (v) => method == 'Bank card' ? req(v) : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: exp,
                      keyboardType: TextInputType.datetime,
                      decoration: const InputDecoration(labelText: 'MM/YY'),
                      validator: (v) {
                        if (method != 'Bank card') return null;
                        return RegExp(r'^(0[1-9]|1[0-2])/\d{2}$').hasMatch((v ?? '').trim())
                            ? null
                            : 'Use MM/YY';
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: cvv,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'CVV'),
                      validator: (v) {
                        if (method != 'Bank card') return null;
                        return RegExp(r'^\d{3,4}$').hasMatch((v ?? '').trim()) ? null : 'Invalid';
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text('Only the last 4 digits are kept on the order. Full card details are not saved.',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ],
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  _kv('Subtotal', tk(cart.subtotal)),
                  _kv('Delivery', tk(deliveryFee)),
                  const Divider(),
                  _kv('Total bill', tk(total), bold: true),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : place,
              child: busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text('Place order · ${tk(total)}'),
            ),
          ],
        ),
      ),
    );
  }
}

class Tracking extends StatelessWidget {
  final String status;
  const Tracking(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (status == 'Cancelled') {
      return Chip(
          avatar: Icon(Icons.cancel, color: cs.error),
          label: const Text('Order cancelled'));
    }
    final idx = orderStatuses.indexOf(status);
    return Column(
      children: [
        for (var i = 0; i < orderStatuses.length; i++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 13,
              backgroundColor: i <= idx ? cs.primary : cs.surfaceContainerHighest,
              child: Icon(i <= idx ? Icons.check : Icons.circle_outlined,
                  size: 14, color: i <= idx ? cs.onPrimary : cs.onSurfaceVariant),
            ),
            title: Text(orderStatuses[i],
                style: TextStyle(
                    fontWeight: i == idx ? FontWeight.w700 : FontWeight.w400,
                    color: i <= idx ? null : cs.onSurfaceVariant)),
          ),
      ],
    );
  }
}

class BillPage extends StatelessWidget {
  final String id;
  final Map<String, dynamic> o;
  final bool fresh;
  const BillPage({super.key, required this.id, required this.o, this.fresh = false});

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final cs = Theme.of(context).colorScheme;
    final code = id.length >= 6 ? id.substring(0, 6).toUpperCase() : id;
    final items = (o['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final d = ((o['createdAt'] as Timestamp?) ?? Timestamp.now()).toDate();
    final date =
        '${d.day}/${d.month}/${d.year}  ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: Text(fresh ? 'Order placed' : 'Order #$code')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (fresh)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                  color: cs.primaryContainer, borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: cs.primary),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('Thanks! Your order is placed.')),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                border: Border.all(color: cs.outlineVariant),
                borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppLogo(b64: st.logo, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(st.name,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                  ],
                ),
                const Divider(height: 24),
                _kv('Order', '#$code'),
                _kv('Date', date),
                _kv('Name', '${o['userName'] ?? ''}'),
                if ('${o['employeeId'] ?? ''}'.isNotEmpty)
                  _kv('Employee ID', '${o['employeeId']}'),
                if ('${o['company'] ?? ''}'.isNotEmpty)
                  _kv('Company', '${o['company']}'),
                if ('${o['department'] ?? ''}'.isNotEmpty)
                  _kv('Department', '${o['department']}'),
                if ('${o['section'] ?? ''}'.isNotEmpty)
                  _kv('Section', '${o['section']}'),
                _kv('Phone', '${o['phone'] ?? ''}'),
                _kv('Address', '${o['address'] ?? ''}'),
                _kv('Payment', '${o['payment'] ?? ''}'),
                const Divider(height: 24),
                for (final i in items)
                  _kv('${i['qty']} x ${i['name']}', tk((i['price'] as num) * (i['qty'] as num))),
                const Divider(height: 24),
                _kv('Subtotal', tk(o['subtotal'] as num)),
                _kv('Delivery', tk(o['delivery'] as num)),
                _kv('Total bill', tk(o['total'] as num), bold: true),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('Order status', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Tracking('${o['status'] ?? 'Placed'}'),
        ],
      ),
    );
  }
}

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text('My orders',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: db.collection('orders').where('userId', isEqualTo: me!.uid).snapshots(),
            builder: (context, s) {
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              final docs = [...s.data!.docs]..sort((a, b) => ts(b).compareTo(ts(a)));
              if (docs.isEmpty) return const Center(child: Text('No orders yet'));
              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: docs.map((d) {
                  final o = d.data() as Map<String, dynamic>;
                  final dt = ts(d).toDate();
                  return Card(
                    elevation: 0,
                    color: cs.surfaceContainerLow,
                    child: ListTile(
                      title: Text('#${d.id.substring(0, 6).toUpperCase()} · ${tk(o['total'] as num)}'),
                      subtitle: Text('${dt.day}/${dt.month}/${dt.year} · ${o['status']}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => BillPage(id: d.id, o: o))),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ),
      ],
    );
  }
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: userRef.snapshots(),
      builder: (context, s) {
        final u = s.data?.data() ?? {};
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
                child: UserAvatar(
                    photo: '${u['photo'] ?? ''}', name: '${u['name'] ?? ''}', radius: 44)),
            const SizedBox(height: 12),
            Center(
                child: Text('${u['name'] ?? ''}',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700))),
            Center(child: Text(me?.email ?? '', style: TextStyle(color: cs.onSurfaceVariant))),
            const SizedBox(height: 12),
            Center(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => EditProfilePage(u: u))),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit profile'),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Employee ID'),
              subtitle: Text('${u['employeeId'] ?? ''}'),
            ),
            ListTile(
              leading: const Icon(Icons.phone_outlined),
              title: const Text('Mobile'),
              subtitle: Text('${u['phone'] ?? ''}'),
            ),
            ListTile(
              leading: const Icon(Icons.business_outlined),
              title: const Text('Company'),
              subtitle: Text('${u['company'] ?? ''}'),
            ),
            ListTile(
              leading: const Icon(Icons.account_tree_outlined),
              title: const Text('Department / Section'),
              subtitle: Text('${u['department'] ?? ''} / ${u['section'] ?? ''}'),
            ),
            if (isAdmin)
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Admin panel'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const AdminHome())),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                context.read<Cart>().clear();
                FirebaseAuth.instance.signOut();
              },
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
            ),
          ],
        );
      },
    );
  }
}

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block, size: 56),
              const SizedBox(height: 12),
              const Text('Your account is blocked',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text('Please contact the admin.'),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
                onPressed: () {
                  context.read<Cart>().clear();
                  FirebaseAuth.instance.signOut();
                },
                child: const Text('Log out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EditProfilePage extends StatefulWidget {
  final Map<String, dynamic> u;
  const EditProfilePage({super.key, required this.u});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: '${widget.u['name'] ?? ''}');
  late final phone = TextEditingController(text: '${widget.u['phone'] ?? ''}');
  late final company = TextEditingController(text: '${widget.u['company'] ?? ''}');
  late final dept = TextEditingController(text: '${widget.u['department'] ?? ''}');
  late final section = TextEditingController(text: '${widget.u['section'] ?? ''}');
  late String photo = '${widget.u['photo'] ?? ''}';
  bool busy = false;

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final np = normPhone(phone.text);
      final err = await changePhone(
          uid: me!.uid,
          email: me!.email ?? '',
          oldP: '${widget.u['phone'] ?? ''}',
          newP: np);
      if (err != null) {
        if (mounted) {
          setState(() => busy = false);
          snack(context, err);
        }
        return;
      }
      await userRef.update({
        'name': name.text.trim(),
        'phone': np,
        'company': company.text.trim(),
        'department': dept.text.trim(),
        'section': section.text.trim(),
        'photo': photo,
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => busy = false);
        snack(context, 'Could not save. Check your internet and try again.');
      }
    }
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
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: GestureDetector(
                onTap: () async {
                  final b = await pickImage(300);
                  if (b != null) setState(() => photo = b);
                },
                child: Stack(
                  children: [
                    UserAvatar(photo: photo, name: name.text, radius: 52),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: cs.primary,
                        child: Icon(Icons.camera_alt, size: 16, color: cs.onPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (photo.isNotEmpty)
              Center(
                child: TextButton(
                    onPressed: () => setState(() => photo = ''),
                    child: const Text('Remove photo')),
              ),
            const SizedBox(height: 12),
            _f(name, 'Employee name', Icons.person_outline),
            _f(phone, 'Mobile no', Icons.phone_outlined,
                type: TextInputType.phone,
                validator: (v) =>
                    normPhone(v ?? '').length == 11 ? null : 'Enter an 11 digit mobile number'),
            _f(company, 'Company name', Icons.business_outlined),
            _f(dept, 'Department', Icons.account_tree_outlined),
            _f(section, 'Section', Icons.groups_outlined),
            TextFormField(
              enabled: false,
              initialValue: '${widget.u['employeeId'] ?? ''}',
              decoration: const InputDecoration(
                  labelText: 'Employee ID (only admin can change)',
                  prefixIcon: Icon(Icons.badge_outlined)),
            ),
            const SizedBox(height: 12),
            TextFormField(
              enabled: false,
              initialValue: me?.email ?? '',
              decoration: const InputDecoration(
                  labelText: 'Email (login)', prefixIcon: Icon(Icons.mail_outline)),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: busy ? null : save,
              child: busy
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save profile'),
            ),
          ],
        ),
      ),
    );
  }
}
