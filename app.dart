import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const TipApp());

// ---------------------------------------------------------------------------
// Data model
// ---------------------------------------------------------------------------

class HistoryItem {
  final int id;
  final String name;
  final DateTime date;
  final String symbol;
  final double bill, tipPercent, tip, tax, discount, total, perPerson;
  final int people;

  HistoryItem({
    required this.id,
    required this.name,
    required this.date,
    required this.symbol,
    required this.bill,
    required this.tipPercent,
    required this.tip,
    required this.tax,
    required this.discount,
    required this.total,
    required this.perPerson,
    required this.people,
  });
}

const Map<String, String> kCurrencies = {
  'INR': '₹',
  'USD': '\$',
  'EUR': '€',
  'GBP': '£',
  'JPY': '¥',
};

String formatMoney(double v, String symbol) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '${neg ? '−' : ''}$symbol$whole.${parts[1]}';
}

// ---------------------------------------------------------------------------
// App state (ChangeNotifier keeps the logic in one place)
// ---------------------------------------------------------------------------

class AppModel extends ChangeNotifier {
  // Inputs
  final billCtrl = TextEditingController();
  final taxCtrl = TextEditingController();
  final discCtrl = TextEditingController();
  double tipPercent = 10;
  int people = 2;

  // Settings
  String currency = 'INR';
  double defaultTip = 10;
  bool darkMode = false;
  bool roundUp = false;

  // History (in memory – see notes on shared_preferences / SQLite)
  final List<HistoryItem> history = [];
  int _nextId = 1;

  String get symbol => kCurrencies[currency]!;

  void changed() => notifyListeners();

  // ----- parsing & validation -----
  double _parse(String s) => double.tryParse(s.trim()) ?? 0;

  double get bill => _parse(billCtrl.text);
  double get taxPercent => _parse(taxCtrl.text);
  double get discountPercent => _parse(discCtrl.text);

  String? get billError {
    final t = billCtrl.text.trim();
    if (t.isEmpty) return 'Enter a bill amount';
    final v = double.tryParse(t);
    if (v == null) return 'Please enter a valid number';
    if (v < 0) return 'Bill cannot be negative';
    return null;
  }

  String? get discountError =>
      discountPercent > 100 ? 'Discount cannot exceed 100%' : null;

  bool get isValid => billError == null && discountError == null;

  // ----- calculations (getters keep everything in sync) -----
  double get discountAmount => isValid ? bill * discountPercent / 100 : 0;
  double get subtotal => isValid ? bill - discountAmount : 0;
  double get taxAmount => subtotal * taxPercent / 100;
  double get tipAmount => subtotal * tipPercent / 100;
  double get total => subtotal + taxAmount + tipAmount;

  double get perPerson {
    final p = people < 1 ? 1 : people;
    final each = total / p;
    return roundUp ? each.ceilToDouble() : each;
  }

  double get roundingDifference => perPerson * people - total;

  // ----- actions -----
  void setPeople(int v) {
    people = v < 1 ? 1 : v;
    notifyListeners();
  }

  void setTip(double v) {
    tipPercent = v;
    notifyListeners();
  }

  void reset() {
    billCtrl.clear();
    taxCtrl.clear();
    discCtrl.clear();
    tipPercent = defaultTip;
    people = 2;
    notifyListeners();
  }

  void save(String name) {
    history.insert(
      0,
      HistoryItem(
        id: _nextId++,
        name: name.trim().isEmpty ? 'Bill ${_nextId - 1}' : name.trim(),
        date: DateTime.now(),
        symbol: symbol,
        bill: bill,
        tipPercent: tipPercent,
        tip: tipAmount,
        tax: taxAmount,
        discount: discountAmount,
        total: total,
        perPerson: perPerson,
        people: people,
      ),
    );
    notifyListeners();
  }

  void deleteHistory(int id) {
    history.removeWhere((h) => h.id == id);
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    notifyListeners();
  }

  String shareSummary() {
    final s = symbol;
    final b = StringBuffer()
      ..writeln('Bill summary')
      ..writeln('Original bill: ${formatMoney(bill, s)}');
    if (discountAmount > 0) {
      b.writeln(
        'Discount (${discountPercent.toStringAsFixed(0)}%): −${formatMoney(discountAmount, s)}',
      );
    }
    if (taxAmount > 0) {
      b.writeln(
        'Tax (${taxPercent.toStringAsFixed(0)}%): ${formatMoney(taxAmount, s)}',
      );
    }
    b
      ..writeln(
        'Tip (${tipPercent.toStringAsFixed(0)}%): ${formatMoney(tipAmount, s)}',
      )
      ..writeln('Total: ${formatMoney(total, s)}')
      ..writeln('Split between $people people')
      ..writeln('Each pays: ${formatMoney(perPerson, s)}');
    return b.toString();
  }

  static String historySummary(HistoryItem h) {
    final s = h.symbol;
    return 'Bill: ${formatMoney(h.bill, s)}\n'
        'Discount: −${formatMoney(h.discount, s)}\n'
        'Tax: ${formatMoney(h.tax, s)}\n'
        'Tip (${h.tipPercent.toStringAsFixed(0)}%): ${formatMoney(h.tip, s)}\n'
        'Total: ${formatMoney(h.total, s)}\n'
        '${h.people} people → ${formatMoney(h.perPerson, s)} each';
  }
}

// ---------------------------------------------------------------------------
// App root
// ---------------------------------------------------------------------------

class TipApp extends StatefulWidget {
  const TipApp({super.key});

  @override
  State<TipApp> createState() => _TipAppState();
}

class _TipAppState extends State<TipApp> {
  final model = AppModel();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) => MaterialApp(
        title: 'Smart Tip Calculator',
        debugShowCheckedModeBanner: false,
        themeMode: model.darkMode ? ThemeMode.dark : ThemeMode.light,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.teal,
          brightness: Brightness.dark,
        ),
        home: HomeShell(model: model),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  final AppModel model;
  const HomeShell({super.key, required this.model});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      CalculatorScreen(model: widget.model),
      HistoryScreen(model: widget.model),
      SettingsScreen(model: widget.model),
    ];
    return Scaffold(
      body: SafeArea(child: pages[index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calculate_outlined),
            selectedIcon: Icon(Icons.calculate),
            label: 'Calculator',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 1 – Calculator
// ---------------------------------------------------------------------------

class CalculatorScreen extends StatelessWidget {
  final AppModel model;
  const CalculatorScreen({super.key, required this.model});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final showError = model.billCtrl.text.isNotEmpty;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Smart Tip Calculator',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Reset',
                  icon: const Icon(Icons.refresh),
                  onPressed: model.reset,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Bill amount
            TextField(
              controller: model.billCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              onChanged: (_) => model.changed(),
              decoration: InputDecoration(
                labelText: 'Bill amount',
                prefixText: '${model.symbol} ',
                border: const OutlineInputBorder(),
                errorText: showError ? model.billError : null,
              ),
            ),
            const SizedBox(height: 16),

            // Tip
            Text(
              'Tip percentage: ${model.tipPercent.toStringAsFixed(0)}%',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Wrap(
              spacing: 8,
              children: [0, 5, 10, 15, 20]
                  .map(
                    (p) => ChoiceChip(
                      label: Text('$p%'),
                      selected: model.tipPercent == p.toDouble(),
                      onSelected: (_) => model.setTip(p.toDouble()),
                    ),
                  )
                  .toList(),
            ),
            Slider(
              value: model.tipPercent.clamp(0, 30),
              min: 0,
              max: 30,
              divisions: 30,
              label: '${model.tipPercent.toStringAsFixed(0)}%',
              onChanged: model.setTip,
            ),

            // Tax & discount
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: model.taxCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    onChanged: (_) => model.changed(),
                    decoration: const InputDecoration(
                      labelText: 'Tax / service %',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: model.discCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    onChanged: (_) => model.changed(),
                    decoration: InputDecoration(
                      labelText: 'Discount %',
                      border: const OutlineInputBorder(),
                      errorText: model.discountError,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // People counter
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('People', style: Theme.of(context).textTheme.titleMedium),
                Row(
                  children: [
                    IconButton.filledTonal(
                      icon: const Icon(Icons.remove),
                      onPressed: model.people > 1
                          ? () => model.setPeople(model.people - 1)
                          : null,
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        '${model.people}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add),
                      onPressed: () => model.setPeople(model.people + 1),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Big result
            Card(
              color: cs.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    Text(
                      'TOTAL PER PERSON',
                      style: TextStyle(
                        letterSpacing: 1.2,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      formatMoney(model.perPerson, model.symbol),
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.bold,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tip ${formatMoney(model.tipAmount, model.symbol)}  •  '
                      'Total ${formatMoney(model.total, model.symbol)}',
                      style: TextStyle(color: cs.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.receipt_long),
              label: const Text('VIEW BREAKDOWN'),
              onPressed: model.isValid
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => BreakdownScreen(model: model),
                      ),
                    )
                  : () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          model.billError ??
                              model.discountError ??
                              'Check your inputs',
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 2 – Breakdown
// ---------------------------------------------------------------------------

class BreakdownScreen extends StatelessWidget {
  final AppModel model;
  const BreakdownScreen({super.key, required this.model});

  Widget _row(BuildContext c, String label, String value, {bool bold = false}) {
    final style = bold
        ? Theme.of(c).textTheme.titleMedium
        : Theme.of(c).textTheme.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = model.symbol;
    return Scaffold(
      appBar: AppBar(title: const Text('Bill Breakdown')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _row(context, 'Original bill', formatMoney(model.bill, s)),
                  _row(
                    context,
                    'Discount (${model.discountPercent.toStringAsFixed(0)}%)',
                    '−${formatMoney(model.discountAmount, s)}',
                  ),
                  _row(context, 'Subtotal', formatMoney(model.subtotal, s)),
                  _row(
                    context,
                    'Tax (${model.taxPercent.toStringAsFixed(0)}%)',
                    formatMoney(model.taxAmount, s),
                  ),
                  _row(
                    context,
                    'Tip (${model.tipPercent.toStringAsFixed(0)}%)',
                    formatMoney(model.tipAmount, s),
                  ),
                  const Divider(),
                  _row(
                    context,
                    'Total bill',
                    formatMoney(model.total, s),
                    bold: true,
                  ),
                  if (model.roundUp)
                    _row(
                      context,
                      'Rounding difference',
                      formatMoney(model.roundingDifference, s),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text('Split between ${model.people} people'),
                  const SizedBox(height: 6),
                  Text(
                    '${formatMoney(model.perPerson, s)} each',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Rule used: discount is applied first; tax and tip are both '
            'calculated on the discounted subtotal.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.share),
                  label: const Text('SHARE BILL'),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: model.shareSummary()),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Summary copied – paste it '
                            'into any chat app',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.save),
                  label: const Text('SAVE'),
                  onPressed: () => _saveDialog(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _saveDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Save calculation'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Name (e.g. Dinner)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (name != null) {
      model.save(name);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Saved to history')));
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Screen 3 – History
// ---------------------------------------------------------------------------

class HistoryScreen extends StatelessWidget {
  final AppModel model;
  const HistoryScreen({super.key, required this.model});

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Calculation History',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  if (model.history.isNotEmpty)
                    TextButton(
                      onPressed: model.clearHistory,
                      child: const Text('Clear all'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: model.history.isEmpty
                  ? const Center(
                      child: Text(
                        'No saved bills yet.\n'
                        'Save one from the breakdown screen.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: model.history.length,
                      itemBuilder: (context, i) {
                        final h = model.history[i];
                        return Card(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          child: ListTile(
                            title: Text(h.name),
                            subtitle: Text(
                              '${formatMoney(h.total, h.symbol)} • ${h.people} people • ${_date(h.date)}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => model.deleteHistory(h.id),
                            ),
                            onTap: () => showDialog(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: Text(h.name),
                                content: Text(AppModel.historySummary(h)),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(c),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Screen 4 – Settings
// ---------------------------------------------------------------------------

class SettingsScreen extends StatelessWidget {
  final AppModel model;
  const SettingsScreen({super.key, required this.model});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Settings', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            ListTile(
              title: const Text('Currency'),
              subtitle: const Text(
                'Display only – no exchange-rate conversion',
              ),
              trailing: DropdownButton<String>(
                value: model.currency,
                items: kCurrencies.entries
                    .map(
                      (e) => DropdownMenuItem(
                        value: e.key,
                        child: Text('${e.key} (${e.value})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    model.currency = v;
                    model.changed();
                  }
                },
              ),
            ),
            ListTile(
              title: Text(
                'Default tip: ${model.defaultTip.toStringAsFixed(0)}%',
              ),
              subtitle: Slider(
                value: model.defaultTip,
                min: 0,
                max: 30,
                divisions: 30,
                onChanged: (v) {
                  model.defaultTip = v;
                  model.changed();
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Dark theme'),
              value: model.darkMode,
              onChanged: (v) {
                model.darkMode = v;
                model.changed();
              },
            ),
            SwitchListTile(
              title: const Text('Round up each share'),
              subtitle: const Text('Rounds to a whole currency unit'),
              value: model.roundUp,
              onChanged: (v) {
                model.roundUp = v;
                model.changed();
              },
            ),
            const Divider(),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('About'),
              subtitle: Text(
                'Smart Tip Calculator – Bill Split & Expense Manager',
              ),
            ),
          ],
        );
      },
    );
  }
}
