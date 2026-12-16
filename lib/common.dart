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

class Product {
  final String id, name, desc, category, bg, img;
  final double price, discount;
  final int stock;
  const Product({
    required this.id,
    required this.name,
    required this.desc,
    required this.category,
    required this.bg,
    required this.img,
    required this.price,
    required this.discount,
    required this.stock,
  });

  factory Product.fromDoc(DocumentSnapshot d) {
    final m = (d.data() as Map<String, dynamic>?) ?? {};
    return Product(
      id: d.id,
      name: '${m['name'] ?? ''}',
      desc: '${m['desc'] ?? ''}',
      category: '${m['category'] ?? ''}',
      bg: '${m['bg'] ?? ''}',
      img: '${m['img'] ?? ''}',
      price: ((m['price'] ?? 0) as num).toDouble(),
      discount: ((m['discount'] ?? 0) as num).toDouble(),
      stock: ((m['stock'] ?? 0) as num).toInt(),
    );
  }

  double get finalPrice => price - price * discount / 100;
}

class CartItem {
  final Product p;
  int qty;
  CartItem(this.p, this.qty);
}

class Cart extends ChangeNotifier {
  final Map<String, CartItem> items = {};

  int get count => items.values.fold<int>(0, (s, i) => s + i.qty);
  double get subtotal =>
      items.values.fold<double>(0, (s, i) => s + i.p.finalPrice * i.qty);

  void add(Product p, [int n = 1]) {
    final cur = items[p.id]?.qty ?? 0;
    final q = math.min(cur + n, p.stock);
    if (q <= 0) return;
    items[p.id] = CartItem(p, q);
    notifyListeners();
  }

  void change(Product p, int d) {
    final cur = items[p.id];
    if (cur == null) return;
    final q = cur.qty + d;
    if (q <= 0) {
      items.remove(p.id);
    } else if (q <= p.stock) {
      cur.qty = q;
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
