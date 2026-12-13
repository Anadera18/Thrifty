import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/product_model.dart';

class CartNotifier extends Notifier<List<ProductModel>> {
  @override
  List<ProductModel> build() => const <ProductModel>[];

  bool contains(String productId) =>
      state.any((item) => item.id == productId);

  bool add(ProductModel product) {
    if (contains(product.id)) return false;
    state = List.unmodifiable([...state, product]);
    return true;
  }

  void remove(ProductModel product) {
    state = List.unmodifiable(
      state.where((item) => item.id != product.id).toList(),
    );
  }

  void removeById(String productId) {
    state = List.unmodifiable(
      state.where((item) => item.id != productId).toList(),
    );
  }

  void clear() {
    state = const <ProductModel>[];
  }
}

final cartProvider = NotifierProvider<CartNotifier, List<ProductModel>>(
  CartNotifier.new,
);

final cartTotalProvider = Provider<int>((ref) {
  final items = ref.watch(cartProvider);
  return items.fold(0, (sum, item) => sum + item.price);
});
