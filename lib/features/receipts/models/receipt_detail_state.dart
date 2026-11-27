import '../../people/models/person_model.dart';
import 'item_model.dart';
import 'receipt_model.dart';

class ReceiptDetailState {
  final Receipt receipt;
  final List<Item> items;
  final List<Person> activePeople;
  final Map<String, Person> peopleMap;

  const ReceiptDetailState({
    required this.receipt,
    required this.items,
    required this.activePeople,
    required this.peopleMap,
  });

  double get total =>
      items.fold<double>(0.0, (sum, item) => sum + (item.itemPrice * item.itemQty));

  int get taggedCount => items.where((i) => i.assignedPersonIds.isNotEmpty).length;

  int get untaggedCount => items.length - taggedCount;
}
