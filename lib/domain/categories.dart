/// The default categories from docs/features.md, in display order.
const defaultCategories = [
  'Food',
  'Groceries',
  'Travel',
  'Shopping',
  'Bills',
  'Fun',
];

/// Words in a merchant name that suggest a category. Checked in this order,
/// so "Metro card recharge" is Travel before it is Bills.
///
/// This is a stand-in until step 3 adds merchant rules.
const _keywords = <String, List<String>>{
  'Food': [
    'swiggy',
    'zomato',
    'restaurant',
    'cafe',
    'dominos',
    'pizza',
    'mcdonald',
    'kfc',
    'starbucks',
    'burger',
    'biryani',
    'dhaba',
  ],
  'Groceries': [
    'blinkit',
    'zepto',
    'bigbasket',
    'instamart',
    'dmart',
    'grocery',
    'grofers',
    'supermarket',
    'kirana',
  ],
  'Travel': [
    'uber',
    'ola',
    'rapido',
    'irctc',
    'metro',
    'petrol',
    'fuel',
    'fastag',
    'indigo',
    'makemytrip',
    'redbus',
    'airways',
  ],
  'Shopping': [
    'amazon',
    'flipkart',
    'myntra',
    'ajio',
    'meesho',
    'nykaa',
    'decathlon',
  ],
  'Bills': [
    'electricity',
    'airtel',
    'jio',
    'vodafone',
    'bescom',
    'broadband',
    'recharge',
    'insurance',
    'gas',
    'water',
  ],
  'Fun': [
    'bookmyshow',
    'netflix',
    'spotify',
    'pvr',
    'inox',
    'hotstar',
    'prime video',
  ],
};

/// A suggested category for a merchant, or null when nothing fits.
/// Matches whole words, so "Ola" is Travel but "Cola Corner" is not.
String? guessCategory(String? merchant) {
  if (merchant == null) return null;
  final words = merchant.toLowerCase().replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  final padded = ' ${words.replaceAll(RegExp(r'\s+'), ' ').trim()} ';
  for (final MapEntry(key: category, value: keys) in _keywords.entries) {
    for (final key in keys) {
      if (padded.contains(' $key ')) {
        return category;
      }
    }
  }
  return null;
}
