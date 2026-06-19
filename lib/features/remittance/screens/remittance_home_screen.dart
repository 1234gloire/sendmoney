import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/services/remittance_service.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/remittance_status.dart';
import '../theme/remittance_theme.dart';
import 'remittance_detail_screen.dart';

/// Accueil de l'app remittance : salutation, bouton "Nouvel envoi",
/// et liste des transferts récents.
class RemittanceHomeScreen extends ConsumerStatefulWidget {
  const RemittanceHomeScreen({super.key});

  @override
  ConsumerState<RemittanceHomeScreen> createState() =>
      _RemittanceHomeScreenState();
}

class _RemittanceHomeScreenState extends ConsumerState<RemittanceHomeScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = RemittanceService.listMyRemittances(limit: 5);
  }

  Future<void> _refresh() async {
    final future = RemittanceService.listMyRemittances(limit: 5);
    setState(() {
      _future = future;
    });
    await future;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final firstName = user?.firstName ?? '';

    return Scaffold(
      backgroundColor: RemitColors.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: RemitColors.accent,
          onRefresh: _refresh,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header(firstName)),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                sliver: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(top: 60),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: RemitColors.accent,
                            ),
                          ),
                        ),
                      );
                    }
                    final items = snap.data ?? [];
                    if (items.isEmpty) {
                      return const SliverToBoxAdapter(child: _EmptyState());
                    }
                    return SliverList.separated(
                      itemCount: items.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        if (i == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Transferts récents',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: RemitColors.textPrimary,
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      context.push(AppRoutes.remittanceHistory),
                                  icon: const Icon(
                                    Icons.history_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Historique'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: RemitColors.accent,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        return _AnimatedEntry(
                          index: i - 1,
                          child: _RemitTile(
                            data: items[i - 1],
                            onHidden: _refresh,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: RemitColors.accent,
        foregroundColor: Colors.white,
        onPressed: () =>
            context.push(AppRoutes.remittance).then((_) => _refresh()),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Nouvel envoi',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _header(String firstName) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [RemitColors.gradientStart, RemitColors.gradientEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      firstName.isEmpty
                          ? 'Bonjour 👋'
                          : 'Bonjour $firstName 👋',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Envoyez de l\'argent à vos proches',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => context.push(AppRoutes.remittanceProfile),
                icon: const Icon(
                  Icons.person_outline_rounded,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          GestureDetector(
            onTap: () =>
                context.push(AppRoutes.remittance).then((_) => _refresh()),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: RemitStyle.brLg,
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: RemitColors.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      color: RemitColors.accent,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nouvel envoi',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: RemitColors.textPrimary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Sénégal ⇄ Congo',
                          style: TextStyle(
                            fontSize: 13,
                            color: RemitColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: RemitColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 70),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: RemitColors.accentSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.public_rounded,
              size: 38,
              color: RemitColors.accent,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Aucun transfert pour l\'instant',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: RemitColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Appuyez sur « Nouvel envoi » pour\nenvoyer de l\'argent à un proche.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: RemitColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Carte d'un transfert dans la liste.
class _RemitTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final Future<void> Function() onHidden;

  const _RemitTile({required this.data, required this.onHidden});

  @override
  Widget build(BuildContext context) {
    final status = (data['status'] as String?) ?? '';
    final recvAmount = (data['receive_amount'] as num?)?.toDouble() ?? 0;
    final recvCur = (data['receive_currency'] as String?) ?? '';
    final name = [
      data['recipient_first_name'],
      data['recipient_last_name'],
    ].where((e) => e != null && '$e'.trim().isNotEmpty).join(' ');
    final phone = (data['recipient_phone'] as String?) ?? '';
    final s = RemitStatusUi.of(status);

    return Dismissible(
      key: ValueKey(data['id'] as String? ?? data.hashCode),
      direction: DismissDirection.startToEnd,
      confirmDismiss: (_) => _confirmHide(context),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: RemitColors.accent,
          borderRadius: RemitStyle.br,
        ),
        child: const Row(
          children: [
            Icon(Icons.visibility_off_outlined, color: Colors.white),
            SizedBox(width: 10),
            Text(
              'Masquer',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => RemittanceDetailScreen(data: data)),
        ),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: RemitColors.surface,
            borderRadius: RemitStyle.br,
            border: Border.all(color: RemitColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: s.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(s.icon, color: s.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? phone : name,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: RemitColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.label,
                      style: TextStyle(fontSize: 12.5, color: s.color),
                    ),
                  ],
                ),
              ),
              Text(
                '${CurrencyFormatter.format(recvAmount)} $recvCur',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: RemitColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmHide(BuildContext context) async {
    final id = data['id'] as String?;
    if (id == null || id.isEmpty) return false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Masquer ce transfert ?'),
        content: const Text(
          'Il sera retiré de vos transferts récents. Le transfert reste conservé pour votre historique légal et le support.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Masquer'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return false;

    final hidden = await RemittanceService.hideRemittance(id);
    if (!context.mounted) return false;

    if (!hidden) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible de masquer ce transfert'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }

    await onHidden();
    if (!context.mounted) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Transfert masqué de la liste'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return true;
  }
}

/// Apparition en fondu + léger glissement vers le haut, décalée selon l'index
/// (effet "staggered" sur la liste).
class _AnimatedEntry extends StatelessWidget {
  final int index;
  final Widget child;
  const _AnimatedEntry({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final delay = (index * 60).clamp(0, 400);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + delay),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 16),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
