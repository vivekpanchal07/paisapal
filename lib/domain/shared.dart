/// Shared money with friends: groups, people, expenses, settlements, and the
/// arithmetic on them. Pure Dart, no Firebase types (rule 5).
library;

import '../core/money.dart';

enum GroupType { group, direct }

enum SplitMode { equal, amount, percent, shares }

enum SettleMethod { upi, cash }

/// Someone who can pay or owe in a group: a signed-in member (id = uid) or a
/// guest not on PaisaPal (id starts with "g_").
class Person {
  const Person({
    required this.id,
    required this.name,
    this.isGuest = false,
    this.email,
    this.upiId,
    this.claimedBy,
    this.uid,
  });

  final String id;
  final String name;
  final bool isGuest;

  /// A guest's email, used to link them when they join.
  final String? email;
  final String? upiId;

  /// For a guest who has joined: their uid.
  final String? claimedBy;

  /// For a guest found on PaisaPal who has not accepted yet: their uid.
  final String? uid;

  bool get isClaimed => claimedBy != null;

  static bool isGuestId(String id) => id.startsWith('g_');
}

class SharedGroup {
  const SharedGroup({
    required this.id,
    required this.name,
    required this.type,
    required this.memberIds,
    required this.createdBy,
    this.memberInfo = const {},
    this.guests = const {},
    this.guestUids = const {},
    this.claims = const {},
  });

  final String id;
  final String name;
  final GroupType type;
  final List<String> memberIds;
  final String createdBy;

  /// uid → (name, upiId).
  final Map<String, ({String name, String? upiId})> memberInfo;

  /// guestId → (name, email).
  final Map<String, ({String name, String? email})> guests;

  /// guestId → uid, for a guest who was found on PaisaPal and has been sent a
  /// request. They stay a guest until they accept.
  final Map<String, String> guestUids;

  /// guestId → uid of the member who took over the guest.
  final Map<String, String> claims;

  /// The person a stored id now stands for: a claimed guest counts as the
  /// member who claimed them.
  String resolve(String personId) => claims[personId] ?? personId;

  /// Everyone who can pay or owe, members first. Claimed guests are left out:
  /// they are their member now.
  List<Person> get people => [
    for (final id in memberIds)
      Person(
        id: id,
        name: memberInfo[id]?.name ?? 'Someone',
        upiId: memberInfo[id]?.upiId,
      ),
    for (final MapEntry(key: id, value: g) in guests.entries)
      if (!claims.containsKey(id))
        Person(
          id: id,
          name: g.name,
          isGuest: true,
          email: g.email,
          uid: guestUids[id],
        ),
  ];

  String nameOf(String personId) {
    final id = resolve(personId);
    return memberInfo[id]?.name ?? guests[id]?.name ?? 'Someone';
  }

  /// Guests that [email] could take over: added with that email, not taken.
  List<Person> guestsMatching(String email) => [
    for (final p in people)
      if (p.isGuest && (p.email?.toLowerCase() == email.toLowerCase())) p,
  ];

  /// Two people splitting without a group: the maker and one friend, first
  /// added as a guest (docs/database.md).
  bool get isDirect => type == GroupType.direct;

  /// In a direct group, the friend as first added. Their code joins as them.
  String? get directGuestId =>
      isDirect && guests.isNotEmpty ? guests.keys.first : null;

  /// In a direct group, the other person from [uid]'s side.
  Person? otherThan(String uid) =>
      people.where((p) => resolve(p.id) != uid).firstOrNull;

  /// What [uid] calls this group: a direct group is named after the friend
  /// (the stored name is the friend's name as the maker typed it).
  String titleFor(String uid) =>
      isDirect ? (otherThan(uid)?.name ?? name) : name;
}

/// Someone to add to a group: by name only, by email, or found on PaisaPal
/// (then [uid] is set).
class NewPerson {
  const NewPerson({required this.name, this.email, this.uid});

  final String name;
  final String? email;
  final String? uid;
}

final _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

bool looksLikeEmail(String text) => _emailShape.hasMatch(text.trim());

/// How many bills in a group [personId] paid or has a share in.
int billsWith(Iterable<SharedExpense> expenses, String personId) => expenses
    .where(
      (e) =>
          !e.deleted &&
          (e.paidBy == personId || e.shares.containsKey(personId)),
    )
    .length;

/// One id per friend across all groups: their uid once on PaisaPal, else
/// "groupId.guestId" (a guest is only known inside its group). Used in the
/// friend page's address.
String friendKey(SharedGroup g, String personId) {
  final id = g.resolve(personId);
  if (!Person.isGuestId(id)) return id;
  return g.guestUids[id] ?? '${g.id}.$id';
}

class SharedExpense {
  const SharedExpense({
    required this.id,
    required this.groupId,
    required this.title,
    required this.amount,
    required this.date,
    required this.paidBy,
    required this.shares,
    required this.splitMode,
    required this.createdBy,
    this.deleted = false,
  });

  final String id;
  final String groupId;
  final String title;
  final Money amount;

  /// UTC.
  final DateTime date;
  final String paidBy;

  /// personId → share. Always adds up to [amount].
  final Map<String, Money> shares;
  final SplitMode splitMode;
  final String createdBy;
  final bool deleted;
}

class Settlement {
  const Settlement({
    required this.id,
    required this.groupId,
    required this.from,
    required this.to,
    required this.amount,
    required this.date,
    required this.method,
    required this.createdBy,
    this.deleted = false,
  });

  final String id;
  final String groupId;
  final String from;
  final String to;
  final Money amount;
  final DateTime date;
  final SettleMethod method;
  final String createdBy;
  final bool deleted;
}

/// One payment that evens up a group: [from] pays [to].
class Transfer {
  const Transfer(this.from, this.to, this.amount);

  final String from;
  final String to;
  final Money amount;

  @override
  bool operator ==(Object other) =>
      other is Transfer &&
      other.from == from &&
      other.to == to &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(from, to, amount);

  @override
  String toString() => 'Transfer($from → $to ${amount.format()})';
}

/// Why a split cannot be saved.
enum SplitProblem {
  noPeople,
  amountsDoNotAddUp,
  percentNot100,
  noShares,
  negative,
}

/// Works out each person's share of [total].
///
/// - equal: [people] split it evenly.
/// - amount: [inputs] are amounts in paise; they must add up to [total].
/// - percent: [inputs] are whole percents; they must add up to 100.
/// - shares: [inputs] are share counts.
///
/// Uneven paise go one at a time to people in order (docs/database.md), so
/// the shares always add up to [total]. Returns the shares, or the problem.
({Map<String, Money>? shares, SplitProblem? problem}) splitBill({
  required Money total,
  required SplitMode mode,
  required List<String> people,
  Map<String, int> inputs = const {},
}) {
  if (people.isEmpty) return (shares: null, problem: SplitProblem.noPeople);
  if (inputs.values.any((v) => v < 0)) {
    return (shares: null, problem: SplitProblem.negative);
  }

  List<Money> parts;
  switch (mode) {
    case SplitMode.equal:
      parts = total.splitEvenly(people.length);
    case SplitMode.amount:
      final sum = people.fold(0, (s, p) => s + (inputs[p] ?? 0));
      if (sum != total.paise) {
        return (shares: null, problem: SplitProblem.amountsDoNotAddUp);
      }
      parts = [for (final p in people) Money(inputs[p] ?? 0)];
    case SplitMode.percent:
      final sum = people.fold(0, (s, p) => s + (inputs[p] ?? 0));
      if (sum != 100) {
        return (shares: null, problem: SplitProblem.percentNot100);
      }
      parts = total.splitByWeights([for (final p in people) inputs[p] ?? 0]);
    case SplitMode.shares:
      final weights = [for (final p in people) inputs[p] ?? 0];
      if (weights.every((w) => w == 0)) {
        return (shares: null, problem: SplitProblem.noShares);
      }
      parts = total.splitByWeights(weights);
  }
  return (
    shares: {for (final (i, p) in people.indexed) p: parts[i]},
    problem: null,
  );
}

/// What each person stands at in a group: positive means the group owes them
/// (they get back), negative means they owe. Worked out from expenses and
/// settlements, never stored. Claimed guests count as their member. Adds up
/// to zero.
Map<String, Money> balances(
  SharedGroup group,
  Iterable<SharedExpense> expenses,
  Iterable<Settlement> settlements,
) {
  final net = <String, int>{};
  void add(String person, int paise) {
    final id = group.resolve(person);
    net[id] = (net[id] ?? 0) + paise;
  }

  for (final e in expenses) {
    if (e.deleted) continue;
    add(e.paidBy, e.amount.paise);
    for (final MapEntry(key: p, value: share) in e.shares.entries) {
      add(p, -share.paise);
    }
  }
  for (final s in settlements) {
    if (s.deleted) continue;
    // Paying someone back raises your balance and lowers theirs.
    add(s.from, s.amount.paise);
    add(s.to, -s.amount.paise);
  }
  return {for (final MapEntry(:key, :value) in net.entries) key: Money(value)};
}

/// The fewest payments (greedy: biggest debtor pays biggest creditor) that
/// bring every balance to zero.
List<Transfer> simplifyDebts(Map<String, Money> balances) {
  final debtors = [
    for (final MapEntry(:key, :value) in balances.entries)
      if (value.isNegative) (id: key, left: -value.paise),
  ];
  final creditors = [
    for (final MapEntry(:key, :value) in balances.entries)
      if (value.paise > 0) (id: key, left: value.paise),
  ];
  // Biggest first; ties by id so the result is always the same.
  int byAmount(({String id, int left}) a, ({String id, int left}) b) =>
      b.left != a.left ? b.left.compareTo(a.left) : a.id.compareTo(b.id);

  final result = <Transfer>[];
  final d = [...debtors];
  final c = [...creditors];
  while (d.isNotEmpty && c.isNotEmpty) {
    d.sort(byAmount);
    c.sort(byAmount);
    final debtor = d.first;
    final creditor = c.first;
    final pay = debtor.left < creditor.left ? debtor.left : creditor.left;
    result.add(Transfer(debtor.id, creditor.id, Money(pay)));
    d[0] = (id: debtor.id, left: debtor.left - pay);
    c[0] = (id: creditor.id, left: creditor.left - pay);
    d.removeWhere((x) => x.left == 0);
    c.removeWhere((x) => x.left == 0);
  }
  return result;
}

/// A 6-character invite code without letters that look alike (no 0/O, 1/I/L).
String inviteCode(int Function(int max) random) {
  const letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  return List.generate(6, (_) => letters[random(letters.length)]).join();
}
