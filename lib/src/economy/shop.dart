import 'package:libremon/src/inventory/transaction.dart';

/// Item stacks use the same integer IDs and caps as InventoryRules. Currency
/// IDs are supplied by the game (coins, tokens, reputation, ...).
class Economy<C extends Object> {
  /// Validate initial stacks and balances against all limits.
  Economy(
    this.rules, {
    Map<int, int> items = const {},
    Map<C, int>? balances,
    int Function(C)? limit,
  }) : limit = limit ?? ((_) => rules.walletLimit) {
    if (!change(items: items, funds: balances)) {
      throw ArgumentError('Invalid initial balances');
    }
  }

  /// Stack capacities and default wallet limit.
  final InventoryRules rules;

  /// Maximum allowed balance per currency.
  final int Function(C) limit;
  final _balances = <C, int>{};
  final _items = <int, int>{};

  /// Number owned, including zero for an absent item.
  int count(int item) => _items[item] ?? 0;

  /// Available funds in the requested currency.
  int balance(C currency) => _balances[currency] ?? 0;

  /// Use for quest rewards, crafting or any all-or-nothing transaction.
  bool change({Map<int, int> items = const {}, Map<C, int>? funds}) {
    final Receipt? receipt = rules.plan(money: 0, count: count, changes: items);
    if (receipt == null) {
      return false;
    }
    final next = <C, int>{};
    if (funds != null) {
      for (final MapEntry<C, int> line in funds.entries) {
        final int n = balance(line.key) + line.value;
        if (n < 0 || n > limit(line.key)) {
          return false;
        }
        next[line.key] = n;
      }
    }
    _balances.addAll(next);
    _items.addAll(receipt.stacks);
    return true;
  }

  /// Transform an immutable target. A null result means no effect and no cost.
  T? use<T extends Object>(int item, T target, T? Function(T) effect) {
    if (count(item) == 0) {
      return null;
    }
    final T? result = effect(target);
    if (result == null || !change(items: {item: -1})) {
      return null;
    }
    return result;
  }
}

/// Price the entire quantity at the current time. Return null if unavailable.
typedef ShopPrice<C> = Map<C, int>? Function(int quantity);

/// Purchase and resale terms for one item.
class ShopOffer<C extends Object> {
  /// Omit either pricing function to disable that direction of trade.
  ShopOffer(this.item, {this.buy, this.sell, this.stock}) {
    if (stock != null && stock! < 0) {
      throw ArgumentError.value(stock);
    }
  }

  /// Inventory ID for this listing.
  final int item;

  /// Cost to buy the requested quantity from the shop.
  final ShopPrice<C>? buy;

  /// Payout for selling the requested quantity to the shop.
  final ShopPrice<C>? sell;

  /// Null is unlimited.
  final int? stock;
}

/// Immutable terms presented to a player before a trade.
class ShopQuote<C extends Object> {
  ShopQuote._(this.item, this.quantity, this.sale, Map<C, int> cost) : cost = Map.unmodifiable(cost);

  /// Inventory ID being exchanged.
  final int item;

  /// Number of items covered by this price.
  final int quantity;

  /// True when the player sells to the merchant.
  final bool sale;

  /// Total amounts charged or paid in each currency.
  final Map<C, int> cost;
}

/// A merchant with live prices and optional stock tracking.
class Shop<C extends Object> {
  /// Create a catalogue with unique item IDs.
  Shop(Iterable<ShopOffer<C>> offers) {
    for (final ShopOffer<C> offer in offers) {
      if (_offers.containsKey(offer.item)) {
        throw ArgumentError('Duplicate offer');
      }
      _offers[offer.item] = offer;
      if (offer.stock != null) {
        _stock[offer.item] = offer.stock!;
      }
    }
  }
  final _offers = <int, ShopOffer<C>>{};
  final _stock = <int, int>{};

  /// Item IDs in display order.
  Iterable<int> get catalog => _offers.keys;

  /// Remaining units, or null for unlimited or unlisted items.
  int? stock(int id) => _stock[id];

  /// Replenish a limited listing without changing a player's inventory.
  void restock(int id, int amount) {
    if (!_stock.containsKey(id) || amount < 0) {
      throw ArgumentError('Invalid restock');
    }
    _stock[id] = _stock[id]! + amount;
  }

  /// Quote a whole transaction, or return null if unavailable.
  ShopQuote<C>? quote(int id, {int quantity = 1, bool sale = false}) {
    final ShopOffer<C>? offer = _offers[id];
    final int? left = stock(id);
    if (offer == null || quantity <= 0 || (!sale && left != null && left < quantity)) {
      return null;
    }
    final Map<C, int>? price = (sale ? offer.sell : offer.buy)?.call(quantity);
    if (price == null) {
      return null;
    }
    if (price.values.any((n) => n < 0)) {
      throw ArgumentError('Negative price');
    }
    return ShopQuote._(id, quantity, sale, price);
  }

  /// Refuse stale prices and re-check all balances, item caps and stock.
  bool trade(Economy<C> customer, ShopQuote<C> accepted) {
    final ShopQuote<C>? fresh = quote(accepted.item, quantity: accepted.quantity, sale: accepted.sale);
    if (fresh == null || fresh.cost.length != accepted.cost.length || fresh.cost.entries.any((e) => accepted.cost[e.key] != e.value)) {
      return false;
    }
    final int amount = fresh.sale ? -fresh.quantity : fresh.quantity;
    if (!customer.change(
      items: {fresh.item: amount},
      funds: {for (final e in fresh.cost.entries) e.key: fresh.sale ? e.value : -e.value},
    )) {
      return false;
    }
    if (_stock.containsKey(fresh.item)) {
      _stock[fresh.item] = _stock[fresh.item]! - amount;
    }
    return true;
  }
}
