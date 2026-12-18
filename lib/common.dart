import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';

final db = FirebaseFirestore.instance;
User? get me => FirebaseAuth.instance.currentUser;
bool get isAdmin => adminEmails.contains((me?.email ?? '').toLowerCase());
DocumentReference<Map<String, dynamic>> get userRef =>
    db.collection('users').doc(me!.uid);

const deliveryFee = 20.0;
const orderStatuses = ['Placed', 'Packed', 'On the way', 'Delivered'];

String normPhone(String v) {
  var d = v.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 13 && d.startsWith('88')) d = d.substring(2);
  return d;
}

String tk(num v) => '৳${v.toStringAsFixed(0)}';
String? req(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

void snack(BuildContext c, String m) {
  ScaffoldMessenger.of(c)
      .showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 2)));
}

Timestamp ts(DocumentSnapshot d) =>
    ((d.data() as Map<String, dynamic>?)?['createdAt'] as Timestamp?) ??
    Timestamp(0, 0);

Color hexColor(String hex, [Color fallback = const Color(0xFF0F6E56)]) {
  var h = hex.replaceAll('#', '').trim();
  if (h.length == 6) h = 'FF$h';
  final v = int.tryParse(h, radix: 16);
  return (v == null || h.length != 8) ? fallback : Color(v);
}

Uint8List? decodeImg(String? b64) {
  if (b64 == null || b64.isEmpty) return null;
  try {
    return base64Decode(b64);
  } catch (_) {
    return null;
  }
}

class AppSettings {
  final String name, logo, color, bkash;
  const AppSettings(
      {this.name = 'My Shop', this.logo = '', this.color = '0F6E56', this.bkash = ''});
  factory AppSettings.fromMap(Map<String, dynamic> m) => AppSettings(
        name: '${m['name'] ?? 'My Shop'}',
        logo: '${m['logo'] ?? ''}',
        color: '${m['color'] ?? '0F6E56'}',
        bkash: '${m['bkash'] ?? ''}',
      );
}

class SizeOpt {
  final String label;
  final double price;
  final int stock;
  const SizeOpt(this.label, this.price, this.stock);
}

class Product {
  final String id, name, desc, category, bg, img, img2;
  final double price, discount;
  final int stock;
  final List<SizeOpt> sizes;
  final bool legacy;
  const Product({
    required this.id,
    required this.name,
    required this.desc,
    required this.category,
    required this.bg,
    required this.img,
    required this.img2,
    required this.price,
    required this.discount,
    required this.stock,
    required this.sizes,
    required this.legacy,
  });

  factory Product.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    final price = ((m['price'] ?? 0) as num).toDouble();
    final stock = ((m['stock'] ?? 0) as num).toInt();
    final raw = (m['sizes'] is List) ? (m['sizes'] as List) : const [];
    final stocks = (m['stocks'] is Map)
        ? Map<String, dynamic>.from(m['stocks'] as Map)
        : <String, dynamic>{};
    var sizes = <SizeOpt>[];
    for (var i = 0; i < raw.length; i++) {
      final s = Map<String, dynamic>.from(raw[i] as Map);
      sizes.add(SizeOpt('${s['label'] ?? ''}', ((s['price'] ?? 0) as num).toDouble(),
          ((stocks['s$i'] ?? 0) as num).toInt()));
    }
    final legacy = sizes.isEmpty;
    if (legacy) sizes = [SizeOpt('', price, stock)];
    return Product(
      id: d.id,
      name: '${m['name'] ?? ''}',
      desc: '${m['desc'] ?? ''}',
      category: '${m['category'] ?? ''}',
      bg: '${m['bg'] ?? ''}',
      img: '${m['img'] ?? ''}',
      img2: '${m['img2'] ?? ''}',
      price: price,
      discount: ((m['discount'] ?? 0) as num).toDouble(),
      stock: stock,
      sizes: sizes,
      legacy: legacy,
    );
  }

  bool get multi => sizes.length > 1;
  double sizePrice(int i) => sizes[i].price - sizes[i].price * discount / 100;
  double get finalPrice {
    final low = sizes.fold<double>(double.infinity, (a, s) => s.price < a ? s.price : a);
    return low - low * discount / 100;
  }
}

class CartItem {
  final Product p;
  final int idx;
  int qty;
  CartItem(this.p, this.idx, this.qty);

  String get key => '${p.id}|$idx';
  String get title =>
      p.sizes[idx].label.isEmpty ? p.name : '${p.name} · ${p.sizes[idx].label}';
  double get price => p.sizePrice(idx);
  int get maxQty => p.sizes[idx].stock;
}

class Cart extends ChangeNotifier {
  final Map<String, CartItem> items = {};

  int get count => items.values.fold<int>(0, (s, i) => s + i.qty);
  double get subtotal => items.values.fold<double>(0, (s, i) => s + i.price * i.qty);

  void add(Product p, int idx, [int n = 1]) {
    final key = '${p.id}|$idx';
    final cur = items[key]?.qty ?? 0;
    final q = math.min(cur + n, p.sizes[idx].stock);
    if (q <= 0) return;
    items[key] = CartItem(p, idx, q);
    notifyListeners();
  }

  void change(CartItem i, int d) {
    final q = i.qty + d;
    if (q <= 0) {
      items.remove(i.key);
    } else if (q <= i.maxQty) {
      i.qty = q;
    }
    notifyListeners();
  }

  void clear() {
    items.clear();
    notifyListeners();
  }
}

class AppLogo extends StatelessWidget {
  final String b64;
  final double size;
  const AppLogo({super.key, required this.b64, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bytes = decodeImg(b64);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: bytes != null
          ? Image.memory(bytes, width: size, height: size, fit: BoxFit.cover)
          : Container(
              width: size,
              height: size,
              color: cs.primary,
              child: Icon(Icons.shopping_bag, color: cs.onPrimary, size: size * 0.55),
            ),
    );
  }
}

class Thumb extends StatelessWidget {
  final Product p;
  final double size;
  const Thumb({super.key, required this.p, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final img = decodeImg(p.img);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: hexColor(p.bg, cs.primaryContainer),
        borderRadius: BorderRadius.circular(12),
      ),
      child: img != null
          ? Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true)
          : Icon(Icons.shopping_basket, size: size * 0.5, color: cs.primary),
    );
  }
}

Future<String?> changePhone({
  required String uid,
  required String email,
  required String oldP,
  required String newP,
}) async {
  final np = normPhone(newP);
  final op = normPhone(oldP);
  if (np.length != 11) return 'Enter an 11 digit mobile number.';
  if (np == op) return null;
  final taken = await db.collection('phoneIndex').doc(np).get();
  if (taken.exists && '${taken.data()?['uid']}' != uid) {
    return 'This mobile number is already used by another account.';
  }
  await db.collection('phoneIndex').doc(np).set({'email': email.toLowerCase(), 'uid': uid});
  if (op.isNotEmpty) {
    try {
      final old = await db.collection('phoneIndex').doc(op).get();
      if (old.exists && '${old.data()?['uid']}' == uid) {
        await db.collection('phoneIndex').doc(op).delete();
      }
    } catch (_) {}
  }
  return null;
}

class UserAvatar extends StatelessWidget {
  final String photo, name;
  final double radius;
  const UserAvatar({super.key, required this.photo, required this.name, this.radius = 24});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bytes = decodeImg(photo);
    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primaryContainer,
      backgroundImage: bytes != null ? MemoryImage(bytes) : null,
      child: bytes != null
          ? null
          : Text(
              name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
              style: TextStyle(fontSize: radius * 0.8, color: cs.onPrimaryContainer),
            ),
    );
  }
}
