/// Final balances for the touched stacks only. Null plans leave all balances
/// unchanged. Recompute just before committing, after any user confirmation.
typedef Receipt = ({int money, Map<int, int> stacks});

/// Limits on bags and wallet.
class InventoryRules {
  /// Rules with a [capacity] per item and a [walletLimit].
  const InventoryRules({required this.capacity, this.walletLimit = 999999});

  /// The most of an item the bag can hold.
  final int Function(int) capacity;

  /// The most money the wallet can hold.
  final int walletLimit;

  /// The most items one can buy or sell at once.
  int tradeLimit({
    required int item,
    required int count,
    required int money,
    required int price,
    required bool sale,
  }) {
    if (price <= 0) {
      return 0;
    }
    final int space = sale ? count : capacity(item) - count;
    final int budget = sale ? walletLimit - money : money;
    if (space <= 0 || budget < 0) {
      return 0;
    }
    return (budget ~/ price).clamp(0, space);
  }

  /// The outcome of a trade, or null when it is not allowed.
  Receipt? plan({
    required int money,
    required int Function(int) count,
    int cash = 0,
    required Map<int, int> changes,
  }) {
    final int balance = money + cash;
    if (balance < 0 || balance > walletLimit) {
      return null;
    }
    final stacks = <int, int>{};
    for (final MapEntry<int, int> line in changes.entries) {
      final int next = count(line.key) + line.value;
      if (next < 0 || next > capacity(line.key)) {
        return null;
      }
      stacks[line.key] = next;
    }
    return (money: balance, stacks: Map<int, int>.unmodifiable(stacks));
  }
}
