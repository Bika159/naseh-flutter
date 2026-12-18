import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../theme.dart';
import '../utils/logo_helper.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/telegram_link_dialog.dart';

String _formatDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

class AdminScreen extends StatefulWidget {
  /// Defaults to all users from Firestore; can be supplied to render the page with given data.
  final Stream<List<AppUser>>? usersStream;
  const AdminScreen({super.key, this.usersStream});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final FirestoreService _firestore = FirestoreService();
  late final Stream<List<AppUser>> _users = widget.usersStream ?? _firestore.getAllUsers();
  late final Stream<Set<String>> _telegramEmails = FirebaseFirestore.instance
      .collection('telegram_links')
      .snapshots()
      .map((s) => s.docs.map((d) => '${d.data()['email'] ?? ''}'.toLowerCase()).toSet())
      .handleError((e) => debugPrint('Telegram links load failed: $e'));
  String _searchQuery = '';
  String? _govFilter;
  String _sort = 'newest';

  int _compare(AppUser a, AppUser b) {
    if (_sort == 'name') return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    // Users without a known signup date go last either way.
    final da = a.createdAt, db = b.createdAt;
    if (da == null || db == null) return da == null ? (db == null ? 0 : 1) : -1;
    return _sort == 'newest' ? db.compareTo(da) : da.compareTo(db);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final isMobile = constraints.maxWidth < 700;
      final pad = isMobile ? 16.0 : 32.0;
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: StreamBuilder<Set<String>>(
          stream: _telegramEmails,
          builder: (context, tgSnap) => StreamBuilder<List<AppUser>>(
          stream: _users,
          builder: (context, snapshot) {
            final telegram = tgSnap.data ?? const <String>{};
            if (snapshot.hasError) {
              return _message(Icons.error_outline_rounded, context.t('admin_load_error'), '${snapshot.error}');
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator(color: kPrimaryColor));
            }
            final allUsers = snapshot.data!;
            final q = _searchQuery.trim().toLowerCase();
            final filtered = allUsers.where((u) {
              final matchesQuery = q.isEmpty || u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q);
              return matchesQuery && (_govFilter == null || u.governorate == _govFilter);
            }).toList()
              ..sort(_compare);

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, isMobile ? 20 : 32, pad, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(isMobile),
                        const SizedBox(height: 18),
                        _stats(allUsers, telegram, isMobile),
                        const SizedBox(height: 14),
                        _govBreakdown(allUsers),
                        const SizedBox(height: 18),
                        _filters(allUsers, isMobile),
                        const SizedBox(height: 16),
                        Text('${filtered.length} ${context.t('users')}',
                            style: const TextStyle(color: kSubtextColor, fontSize: 12, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: EmptyStateWidget(icon: Icons.person_search_outlined, title: context.t('No users found matching filters.')),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 120),
                    sliver: SliverList.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, i) => AnimatedEntry(
                        key: ValueKey(filtered[i].uid),
                        delay: Duration(milliseconds: 30 + (i.clamp(0, 10)) * 40),
                        child: _UserCard(
                          user: filtered[i],
                          isMobile: isMobile,
                          hasTelegram: telegram.contains(filtered[i].email.toLowerCase()),
                          onTap: () => _showUserDetails(filtered[i], isMobile, telegram.contains(filtered[i].email.toLowerCase())),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        ),
      );
    });
  }

  Widget _message(IconData icon, String title, String detail) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.redAccent, size: 48),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: kSubtextColor, fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _header(bool isMobile) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.t('Admin Dashboard'),
            style: GoogleFonts.manrope(fontSize: isMobile ? 24 : 32, fontWeight: FontWeight.w900, color: Colors.white)),
        const SizedBox(height: 2),
        Text(context.t('Everyone registered on Naseh'), style: const TextStyle(color: kSubtextColor, fontSize: 13)),
      ],
    );
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: kPrimaryColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kPrimaryColor.withOpacity(0.5)),
      ),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.security_rounded, color: kPrimaryColor, size: 16),
        SizedBox(width: 6),
        Text('ADMIN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: kPrimaryColor, letterSpacing: 1)),
      ]),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Expanded(child: title), const SizedBox(width: 12), badge],
    );
  }

  Widget _stats(List<AppUser> users, Set<String> telegram, bool isMobile) {
    final now = DateTime.now();
    int joinedWithin(int days) => users.where((u) => u.createdAt != null && now.difference(u.createdAt!).inDays < days).length;
    final linked = users.where((u) => telegram.contains(u.email.toLowerCase())).length;
    Widget tile(String label, String value, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: kSurfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: kSubtextColor),
                const SizedBox(height: 8),
                Text(value, style: GoogleFonts.manrope(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kSubtextColor, fontSize: 11)),
              ],
            ),
          ),
        );
    final tiles = [
      tile(context.t('users'), '${users.length}', Icons.people_alt_rounded),
      tile(context.t('New this week'), '${joinedWithin(7)}', Icons.person_add_alt_1_rounded),
      tile(context.t('New this month'), '${joinedWithin(30)}', Icons.calendar_month_rounded),
      tile(context.t('Linked Telegram'), '$linked', Icons.send_rounded),
    ];
    const gap = SizedBox(width: 10);
    if (isMobile) {
      return Column(children: [
        Row(children: [tiles[0], gap, tiles[1]]),
        const SizedBox(height: 10),
        Row(children: [tiles[2], gap, tiles[3]]),
      ]);
    }
    return Row(children: [tiles[0], gap, tiles[1], gap, tiles[2], gap, tiles[3]]);
  }

  /// Users per governorate, largest first; tapping a bar filters the list.
  Widget _govBreakdown(List<AppUser> users) {
    final counts = <String, int>{};
    for (final u in users) {
      final g = u.governorate.isEmpty ? '-' : u.governorate;
      counts[g] = (counts[g] ?? 0) + 1;
    }
    final top = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (top.isEmpty) return const SizedBox.shrink();
    final max = top.first.value;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.t('Users by governorate'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 10),
          for (final e in top.take(6))
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: e.key == '-' ? null : () => setState(() => _govFilter = _govFilter == e.key ? null : e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(
                    width: 110,
                    child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: _govFilter == e.key ? kPrimaryColor : kSubtextColor)),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: e.value / max,
                        minHeight: 8,
                        backgroundColor: Colors.white.withOpacity(0.05),
                        color: _govFilter == null || _govFilter == e.key ? kPrimaryColor : kPrimaryColor.withOpacity(0.35),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(width: 24, child: Text('${e.value}', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filters(List<AppUser> users, bool isMobile) {
    final govs = users.map((u) => u.governorate).where((g) => g.isNotEmpty).toSet().toList()..sort();
    final search = TextField(
      onChanged: (v) => setState(() => _searchQuery = v),
      decoration: InputDecoration(
        hintText: context.t('Search by name or email...'),
        prefixIcon: const Icon(Icons.search, color: kSubtextColor),
        filled: true,
        fillColor: kSurfaceColor,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
    final gov = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: kSurfaceColor, borderRadius: BorderRadius.circular(12)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _govFilter,
          isExpanded: isMobile,
          hint: Text(context.t('All Governorates'), style: const TextStyle(color: kSubtextColor)),
          dropdownColor: kSurfaceColor,
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(context.t('All Governorates'))),
            ...govs.map((g) => DropdownMenuItem<String?>(value: g, child: Text(g))),
          ],
          onChanged: (v) => setState(() => _govFilter = v),
        ),
      ),
    );
    final sort = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: kSurfaceColor, borderRadius: BorderRadius.circular(12)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _sort,
          isExpanded: isMobile,
          dropdownColor: kSurfaceColor,
          icon: const Icon(Icons.sort_rounded, color: kSubtextColor),
          items: [
            DropdownMenuItem(value: 'newest', child: Text(context.t('Newest first'))),
            DropdownMenuItem(value: 'oldest', child: Text(context.t('Oldest first'))),
            DropdownMenuItem(value: 'name', child: Text(context.t('By name'))),
          ],
          onChanged: (v) => setState(() => _sort = v ?? 'newest'),
        ),
      ),
    );
    if (isMobile) {
      return Column(children: [
        search,
        const SizedBox(height: 10),
        Row(children: [Expanded(child: gov), const SizedBox(width: 10), Expanded(child: sort)]),
      ]);
    }
    return Row(children: [Expanded(child: search), const SizedBox(width: 12), gov, const SizedBox(width: 12), sort]);
  }

  Future<void> _deleteUser(AppUser user, BuildContext sheetCtx) async {
    final label = user.name.isEmpty ? user.email : user.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: kSurfaceColor,
        title: Text(context.t('Delete account?'), style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        content: Text('${context.t('delete_account_warning')}\n\n$label\n${user.email}', style: const TextStyle(height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.t('Cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.t('Delete permanently')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      // Login first: if that fails nothing is deleted, so the account is never left half-removed.
      if (user.email.isNotEmpty) {
        final token = await AuthService.currentUser?.getIdToken();
        final res = await http.post(
          Uri.parse('${TelegramLinkDialog.botBaseUrl}/admin/delete-user'),
          headers: {'authorization': 'Bearer $token', 'content-type': 'application/json'},
          body: jsonEncode({'email': user.email}),
        );
        if (res.statusCode != 200) throw Exception('${res.statusCode}: ${res.body}');
      }
      await _firestore.deleteUserData(user);
      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
      messenger.showSnackBar(SnackBar(content: Text('${context.t('Account deleted')}: $label')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(backgroundColor: Colors.redAccent, content: Text('${context.t('Delete failed')}: $e')));
    }
  }

  void _showUserDetails(AppUser user, bool isMobile, bool hasTelegram) {
    final isAdminUser = user.role == 'admin' || user.email.toLowerCase() == kAdminEmail;
    final provider = Provider.of<BudgetProvider>(context, listen: false);
    showModalBottomSheet(
      context: context,
      backgroundColor: kBgColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * (isMobile ? 0.9 : 0.8),
          child: Padding(
            padding: EdgeInsets.fromLTRB(isMobile ? 18 : 32, 12, isMobile ? 18 : 32, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Avatar(name: user.name, radius: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name.isEmpty ? user.email : user.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.manrope(fontSize: isMobile ? 18 : 22, fontWeight: FontWeight.w800)),
                          Text(user.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kSubtextColor, fontSize: 12)),
                        ],
                      ),
                    ),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                  ],
                ),
                const Divider(height: 28, color: Colors.white10),
                Expanded(
                  child: ListView(
                    children: [
                      _detailRow(context.t('Governorate'), user.governorate),
                      _detailRow(context.t('Role'), isAdminUser ? 'admin' : 'user'),
                      _detailRow(context.t('Joined'), user.createdAt == null ? '' : _formatDate(user.createdAt!)),
                      _detailRow(context.t('Telegram'), context.t(hasTelegram ? 'Linked' : 'Not linked')),
                      const SizedBox(height: 20),
                      _sectionTitle(context.t('Wallets')),
                      StreamBuilder<List<Wallet>>(
                        stream: _firestore.getWallets(user.uid),
                        builder: (context, snap) {
                          if (snap.hasError) return Text('${snap.error}', style: const TextStyle(color: Colors.redAccent, fontSize: 12));
                          if (!snap.hasData) return const LinearProgressIndicator(color: kPrimaryColor);
                          final wallets = snap.data!;
                          if (wallets.isEmpty) return Text(context.t('No wallets found.'), style: const TextStyle(color: kSubtextColor));
                          return Column(
                            children: wallets.map((w) {
                              final egpVal = _firestore.getWalletEgpValueForUser(w, provider.rates);
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: LogoHelper.brandLogo(name: w.name, assetType: w.assetType, size: 36),
                                title: Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                  w.multiAssets != null && w.multiAssets!.isNotEmpty
                                      ? w.multiAssets!.entries.map((e) => '${e.value} ${e.key}').join(' + ')
                                      : '${w.balance} ${w.currency}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: kSubtextColor),
                                ),
                                trailing: Text(provider.formatValue(egpVal),
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                              );
                            }).toList(),
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      _sectionTitle(context.t('Recent activity')),
                      StreamBuilder<List<TransactionLog>>(
                        stream: _firestore.getTransactions(user.uid),
                        builder: (context, snap) {
                          if (snap.hasError) return Text('${snap.error}', style: const TextStyle(color: Colors.redAccent, fontSize: 12));
                          if (!snap.hasData) return const LinearProgressIndicator(color: kPrimaryColor);
                          final logs = snap.data!..sort((a, b) => b.timestamp.compareTo(a.timestamp));
                          if (logs.isEmpty) return Text(context.t('No transactions yet.'), style: const TextStyle(color: kSubtextColor));
                          return Column(
                            children: logs.take(10).map((l) => ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: Text(l.action, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(l.entityName, maxLines: 2, overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: kSubtextColor, fontSize: 11)),
                                  trailing: Text(
                                    '${l.timestamp.day}/${l.timestamp.month}/${l.timestamp.year}',
                                    style: const TextStyle(color: kSubtextColor, fontSize: 11),
                                  ),
                                )).toList(),
                          );
                        },
                      ),
                      if (!isAdminUser) ...[
                        const SizedBox(height: 28),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: () => _deleteUser(user, ctx),
                          icon: const Icon(Icons.delete_forever_rounded),
                          label: Text(context.t('Delete account')),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kPrimaryColor)),
      );

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: kSubtextColor)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value.isEmpty ? '-' : value,
                textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String name;
  final double radius;
  const _Avatar({required this.name, this.radius = 22});

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: kPrimaryColor.withOpacity(0.12),
      child: Text(letter, style: TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold, fontSize: radius * 0.8)),
    );
  }
}

class _UserCard extends StatelessWidget {
  final AppUser user;
  final bool isMobile;
  final bool hasTelegram;
  final VoidCallback onTap;
  const _UserCard({required this.user, required this.isMobile, required this.onTap, this.hasTelegram = false});

  @override
  Widget build(BuildContext context) {
    final isAdmin = user.role == 'admin' || user.email.toLowerCase() == kAdminEmail;
    final chips = [
      if (user.governorate.isNotEmpty) _chip(user.governorate, Icons.location_on_rounded, kSubtextColor),
      if (user.createdAt != null) _chip(_formatDate(user.createdAt!), Icons.event_rounded, kSubtextColor),
      if (hasTelegram) _chip('Telegram', Icons.send_rounded, Colors.lightBlueAccent),
      _chip(isAdmin ? 'ADMIN' : 'USER', Icons.badge_rounded, isAdmin ? Colors.orangeAccent : kPrimaryColor),
    ];
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(user.name.isEmpty ? user.email : user.name,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(user.email,
            maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr,
            style: const TextStyle(color: kSubtextColor, fontSize: 12)),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: kSurfaceColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: isMobile
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        _Avatar(name: user.name, radius: 20),
                        const SizedBox(width: 12),
                        Expanded(child: identity),
                        const Icon(Icons.chevron_right_rounded, color: kSubtextColor),
                      ]),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 6, children: chips),
                    ],
                  )
                : Row(children: [
                    _Avatar(name: user.name, radius: 22),
                    const SizedBox(width: 16),
                    Expanded(child: identity),
                    const SizedBox(width: 12),
                    ...chips.expand((c) => [c, const SizedBox(width: 8)]),
                    const Icon(Icons.chevron_right_rounded, color: kSubtextColor),
                  ]),
          ),
        ),
      ),
    );
  }

  Widget _chip(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold)),
      ]),
    );
  }
}
