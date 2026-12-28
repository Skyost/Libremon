# Items, shops and quests

## Inventory

`InventoryRules` plans purchases, sales and changes of several items at once against stack
capacities and the wallet limit. `plan` returns a `Receipt` with the new money and stacks, or
null when the change is impossible, so nothing is applied halfway.

### Using and holding items

`ItemUse.apply` checks the global target condition, runs every effect in
order and reports whether any effect changed the target. Debit one item on
success. For a held item, use `EquipmentSlot.canTrigger` again just before
a queued effect. `exchange` checks restrictions on both slots before either
write. `consume` remembers the spent item and `restore` requires a free slot.

## Shops and quests

```dart
final bag = Economy<String>(
  InventoryRules(capacity: (_) => 20),
  balances: {'coins': 60, 'tokens': 2},
);
final shop = Shop<String>([
  ShopOffer(7, stock: 5, buy: (n) => {'coins': n * 10, 'tokens': n}),
]);
final quests = QuestLog<bool, int>([
  Quest('garden', reward: 7, steps: [
    QuestStep('plant', target: 3),
    QuestStep('water', when: (raining) => !raining),
  ]),
]);

void finishInRain() {
  quests.start('garden', true);
  quests.record('garden', 'plant', true, amount: 3);
  quests.claim('garden', (item) => bag.change(items: {item: 1}));
}
```

A quest's `requires` lists other claimed quests. Conditions are evaluated when
entering a step. Keep `quests.toJson()` in your `SaveCodec` payload, then restore
with `quests.restore(payload['quests'])` after rebuilding definitions. Objective IDs
must remain stable. An invalid restore leaves progress intact. A reward callback
returns false if it cannot grant the whole reward. The player may then try again.

A price callback quotes the whole quantity and may use a discount, the time or
the current stock. Show `shop.quote(7, quantity: 2)` to the player. Pass the
accepted quote to `shop.trade(bag, quote)` to recheck price, stock, balances and
item limits atomically. Use `sale: true` for a sale to a merchant with a sell price.
For a consumable, `bag.use(item, target, effect)` expects a pure transformation
returning the updated target, or null to leave both target and inventory intact.

## Awards and records

Keep counters, medals and awards in the game's save. `Distinction.grant`
returns true only on first grant. `Records.trophies` returns each threshold
crossed since the prior score.
