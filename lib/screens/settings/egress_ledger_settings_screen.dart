import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../database/drift_local_brain.dart';
import '../../di/locator.dart';
import '../../services/egress_ledger_service.dart';
import '../../widgets/navigation/breadcrumb_bar.dart';

/// Egress Ledger Settings Screen — shows the on-device egress ledger
class EgressLedgerSettingsScreen extends StatefulWidget {
  const EgressLedgerSettingsScreen({super.key});

  @override
  State<EgressLedgerSettingsScreen> createState() =>
      _EgressLedgerSettingsScreenState();
}

class _EgressLedgerSettingsScreenState
    extends State<EgressLedgerSettingsScreen> {
  final EgressLedgerService _ledger = serviceLocator.get<EgressLedgerService>();
  late Future<List<EgressLedgerData>> _entriesFuture;

  @override
  void initState() {
    super.initState();
    _entriesFuture = _ledger.list(limit: 500);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacing = MediaQuery.of(context).padding;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Egress Ledger'),
        elevation: 0,
        leading: BackButton(
          onPressed: () => context.go('/config'),
        ),
      ),
      body: Column(
        children: [
          const AutoBreadcrumbBar(),
          Expanded(
            child: FutureBuilder<List<EgressLedgerData>>(
              future: _entriesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                      child: Text('Error loading ledger: ${snapshot.error}'));
                }
                final entries = snapshot.data ?? [];

                if (entries.isEmpty) {
                  return const Center(
                      child: Text('No egress events recorded yet.'));
                }

                return ListView.builder(
                  padding: EdgeInsets.all(spacing.left),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 4),
                      child: ListTile(
                        title: Text(entry.host),
                        subtitle: Text(entry.reason),
                        trailing: Icon(
                          entry.allowed ? Icons.check_circle : Icons.block,
                          color: entry.allowed
                              ? Colors.green
                              : theme.colorScheme.error,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                        visualDensity: VisualDensity.compact,
                        dense: true,
                        onTap: () => _showEntryDetails(context, entry),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showEntryDetails(BuildContext context, EgressLedgerData entry) {
    final formattedTime =
        DateFormat.yMd().add_jms().format(entry.timestamp.toLocal());

    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Egress Event Details',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                _detailRow(context, 'Host:', entry.host),
                _detailRow(context, 'Reason:', entry.reason),
                _detailRow(context, 'Allowed:', entry.allowed.toString()),
                _detailRow(context, 'Timestamp:', formattedTime),
                const SizedBox(height: 24),
                Center(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}