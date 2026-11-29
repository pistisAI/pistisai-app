/// A user-editable expense category. Generic defaults only; nothing here is
/// specific to a business sector.
class BookkeepingAccount {
  const BookkeepingAccount({
    required this.code,
    required this.name,
    this.keywords = const <String>[],
  });

  factory BookkeepingAccount.fromJson(Map<String, dynamic> json) =>
      BookkeepingAccount(
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        keywords: ((json['keywords'] as List<dynamic>?) ?? const <dynamic>[])
            .whereType<String>()
            .toList(),
      );

  final String code;
  final String name;

  /// Lower-case words that suggest this category when found in a vendor name
  /// or receipt text.
  final List<String> keywords;

  BookkeepingAccount copyWith({
    String? code,
    String? name,
    List<String>? keywords,
  }) =>
      BookkeepingAccount(
        code: code ?? this.code,
        name: name ?? this.name,
        keywords: keywords ?? this.keywords,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'name': name,
        'keywords': keywords,
      };
}

/// Generic starting chart of accounts. [french] picks the display names; the
/// keyword lists cover English and French vendor words either way.
List<BookkeepingAccount> defaultChartOfAccounts({bool french = false}) {
  String n(String en, String fr) => french ? fr : en;
  return <BookkeepingAccount>[
    BookkeepingAccount(
      code: '5100',
      name: n('Office supplies', 'Fournitures de bureau'),
      keywords: const <String>[
        'office',
        'staples',
        'paper',
        'papeterie',
        'bureau',
        'fourniture',
        'stationery',
        'ink',
        'encre',
      ],
    ),
    BookkeepingAccount(
      code: '5200',
      name: n('Meals and entertainment', 'Repas et divertissement'),
      keywords: const <String>[
        'restaurant',
        'cafe',
        'café',
        'coffee',
        'bistro',
        'pizza',
        'burger',
        'grill',
        'traiteur',
        'boulangerie',
        'bakery',
        'resto',
      ],
    ),
    BookkeepingAccount(
      code: '5300',
      name: n('Travel', 'Déplacements'),
      keywords: const <String>[
        'hotel',
        'hôtel',
        'airline',
        'train',
        'taxi',
        'uber',
        'parking',
        'stationnement',
        'via rail',
        'motel',
        'autobus',
      ],
    ),
    BookkeepingAccount(
      code: '5400',
      name: n('Vehicle and fuel', 'Véhicule et carburant'),
      keywords: const <String>[
        'fuel',
        'gas station',
        'essence',
        'carburant',
        'petro',
        'shell',
        'esso',
        'garage',
        'pneu',
        'tire',
      ],
    ),
    BookkeepingAccount(
      code: '5500',
      name: n('Utilities', 'Services publics'),
      keywords: const <String>[
        'electric',
        'hydro',
        'water',
        'électricité',
        'electricite',
        'heating',
        'chauffage',
        'gaz naturel',
      ],
    ),
    BookkeepingAccount(
      code: '5600',
      name: n('Telecommunications', 'Télécommunications'),
      keywords: const <String>[
        'telecom',
        'mobile',
        'wireless',
        'internet',
        'phone',
        'téléphone',
        'telephone',
        'cellulaire',
        'fibre',
      ],
    ),
    BookkeepingAccount(
      code: '5700',
      name: n('Software and subscriptions', 'Logiciels et abonnements'),
      keywords: const <String>[
        'software',
        'logiciel',
        'subscription',
        'abonnement',
        'saas',
        'cloud',
        'hosting',
        'hébergement',
        'license',
        'licence',
      ],
    ),
    BookkeepingAccount(
      code: '5800',
      name: n('Professional fees', 'Honoraires professionnels'),
      keywords: const <String>[
        'accountant',
        'comptable',
        'lawyer',
        'avocat',
        'consulting',
        'consultant',
        'honoraires',
      ],
    ),
    BookkeepingAccount(
      code: '5900',
      name: n('Rent', 'Loyer'),
      keywords: const <String>['rent', 'loyer', 'lease', 'bail'],
    ),
    BookkeepingAccount(
      code: '6000',
      name: n('Insurance', 'Assurances'),
      keywords: const <String>['insurance', 'assurance', 'assureur'],
    ),
    BookkeepingAccount(
      code: '6100',
      name: n('Bank charges', 'Frais bancaires'),
      keywords: const <String>[
        'bank fee',
        'service charge',
        'frais bancaires',
        'frais de service',
        'interest',
        'intérêt',
      ],
    ),
    BookkeepingAccount(
      code: '6200',
      name: n('Advertising', 'Publicité'),
      keywords: const <String>[
        'advertising',
        'publicité',
        'publicite',
        'marketing',
        'impression',
      ],
    ),
    BookkeepingAccount(
      code: '6900',
      name: n('Other expenses', 'Autres dépenses'),
    ),
  ];
}

/// A category suggestion. It is only a suggestion until a person accepts it.
class CategorySuggestion {
  const CategorySuggestion(this.account, this.keyword);
  final BookkeepingAccount account;

  /// The keyword that matched.
  final String keyword;
}

/// Rule-based, fully local suggestion: the first account whose keyword occurs
/// in [text]. Returns null when nothing matches (no guessing).
CategorySuggestion? suggestCategory(
  String text,
  List<BookkeepingAccount> accounts,
) {
  final String haystack = text.toLowerCase();
  for (final BookkeepingAccount a in accounts) {
    for (final String k in a.keywords) {
      final String needle = k.trim().toLowerCase();
      if (needle.isEmpty) continue;
      if (haystack.contains(needle)) return CategorySuggestion(a, needle);
    }
  }
  return null;
}
