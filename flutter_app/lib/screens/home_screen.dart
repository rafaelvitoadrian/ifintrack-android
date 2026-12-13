import 'package:flutter/material.dart';

import '../service/access_store.dart';
import '../service/session_store.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../widgets/account_picker.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import 'account_screen.dart';
import 'ai_screen.dart';
import 'dashboard_screen.dart';
import 'kategori_screen.dart';
import 'pengaturan_screen.dart';
import 'report_screen.dart';
import 'transaksi_screen.dart';
import 'users_screen.dart';
import 'bank_notifications_screen.dart';
import '../service/bank_notification_service.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const HomeScreen({super.key, required this.onLogout});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  String? _route;
  final _pages = <int, Widget>{};
  final _hidden = ValueNotifier(false);
  String _dataKey = '';
  static const _tabs = [
    (
      route: 'dashboard',
      label: 'Beranda',
      icon: Icons.home_outlined,
      active: Icons.home_rounded
    ),
    (
      route: 'transaksi',
      label: 'Transaksi',
      icon: Icons.swap_vert_rounded,
      active: Icons.swap_vert_rounded
    ),
    (
      route: 'akun',
      label: 'Kantong',
      icon: Icons.account_balance_wallet_outlined,
      active: Icons.account_balance_wallet_rounded
    ),
    (
      route: 'report',
      label: 'Analitik',
      icon: Icons.donut_large_outlined,
      active: Icons.donut_large_rounded
    ),
    (
      route: 'more',
      label: 'Lainnya',
      icon: Icons.grid_view_outlined,
      active: Icons.grid_view_rounded
    ),
  ];
  List<int> get _visibleTabs => [
        for (var i = 0; i < _tabs.length; i++)
          if (i == 4 || AccessStore.instance.canRoute(_tabs[i].route)) i
      ];

  @override
  void initState() {
    super.initState();
    _tab = _visibleTabs.first;
    _dataKey =
        '${AppStore.instance.activeAccountId}:${AppStore.instance.dataRevision}';
    AppStore.instance.addListener(_onStore);
    AccessStore.instance.addListener(_onAccess);
  }

  @override
  void dispose() {
    AppStore.instance.removeListener(_onStore);
    AccessStore.instance.removeListener(_onAccess);
    _hidden.dispose();
    super.dispose();
  }

  void _onAccess() {
    setState(() {
      _pages.clear();
      if (!_visibleTabs.contains(_tab)) _tab = _visibleTabs.first;
      if (_route != null && !AccessStore.instance.canRoute(_route!)) {
        _route = null;
      }
    });
  }

  void _onStore() {
    final store = AppStore.instance;
    final key = '${store.activeAccountId}:${store.dataRevision}';
    if (key == _dataKey || !mounted) return;
    setState(() {
      _dataKey = key;
      _pages.clear();
    });
  }

  void _open(String route) {
    if (AccessStore.instance.canRoute(route)) setState(() => _route = route);
  }

  Widget _routePage(String route) => switch (route) {
        'dashboard' => DashboardScreen(
            onViewTransactions: AccessStore.instance.canRoute('transaksi')
                ? () => setState(() => _tab = 1)
                : null,
            onViewAccounts: AccessStore.instance.canRoute('akun')
                ? () => setState(() => _tab = 2)
                : null,
            onViewReport: AccessStore.instance.canRoute('report')
                ? () => setState(() => _tab = 3)
                : null),
        'transaksi' => const TransaksiScreen(),
        'akun' => const AccountScreen(),
        'report' => const ReportScreen(),
        'kategori' => const KategoriScreen(),
        'users' => const UsersScreen(),
        'pengaturan' => PengaturanScreen(onLogout: widget.onLogout),
        _ => _MoreScreen(onOpen: _open, onLogout: _confirmLogout),
      };

  @override
  Widget build(BuildContext context) {
    final tabs = _visibleTabs;
    if (!tabs.contains(_tab)) _tab = tabs.first;
    final size = MediaQuery.sizeOf(context);
    final showNavigation = _route == null && tabs.length > 1;
    final rail = showNavigation && size.width >= 840 && size.height >= 580;
    void select(int index) => setState(() => _tab = tabs[index]);
    _pages.putIfAbsent(_tab, () => _routePage(_tabs[_tab].route));
    final compact = MediaQuery.sizeOf(context).width < 380 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return PopScope(
      canPop: _route == null && _tab == tabs.first,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          setState(() {
            if (_route == null) _tab = tabs.first;
            _route = null;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: _route != null
              ? BackButton(onPressed: () => setState(() => _route = null))
              : Builder(
                  builder: (ctx) => IconButton(
                      tooltip: 'Buka menu',
                      icon: const Icon(Icons.menu_rounded),
                      onPressed: () => Scaffold.of(ctx).openDrawer())),
          titleSpacing: 0,
          title: MediaQuery.sizeOf(context).width < 600
              ? const IfinMark(size: 32)
              : const IfinWordmark(markSize: 30),
          actions: [
            if (canUseBankInbox)
              ListenableBuilder(
                  listenable: BankNotificationService.instance,
                  builder: (context, _) => IconButton(
                        tooltip: 'Notifikasi bank',
                        icon: Badge(
                            isLabelVisible:
                                BankNotificationService.instance.pendingCount >
                                    0,
                            label: Text(
                                '${BankNotificationService.instance.pendingCount}'),
                            child: const Icon(Icons.notifications_outlined)),
                        onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const BankNotificationsScreen())),
                      )),
            if (AccessStore.instance.can('akun'))
              ListenableBuilder(
                  listenable: AppStore.instance,
                  builder: (context, _) {
                    final account = AppStore.instance.activeAccount;
                    return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              shape: const StadiumBorder(),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: const Size(48, 44)),
                          onPressed: () => pickAccountAndActivate(
                            context,
                            hideBalance: _hidden.value,
                          ),
                          icon: const Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 18),
                          label: ConstrainedBox(
                              constraints:
                                  BoxConstraints(maxWidth: compact ? 92 : 130),
                              child: Text(
                                  '${account?['name'] ?? 'Pilih kantong'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)),
                        ));
                  }),
            if (!compact && AccessStore.instance.can('ai'))
              IconButton(
                  tooltip: 'Tanya AI',
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const AiScreen())),
                  icon: const Icon(Icons.smart_toy_outlined)),
          ],
        ),
        drawer: Drawer(
            child: SafeArea(
                child: ListView(padding: const EdgeInsets.all(20), children: [
          const IfinWordmark(markSize: 42),
          const SizedBox(height: 24),
          Text(SessionStore.instance.identity,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Divider(),
          for (final item in _moreItems
              .where((i) => AccessStore.instance.canRoute(i.route)))
            ListTile(
                leading: MenuIcon(icon: item.icon, color: item.color),
                title: Text(item.label),
                onTap: () {
                  Navigator.pop(context);
                  _open(item.route);
                }),
          const Divider(),
          if (canUseBankInbox)
            ListTile(
                leading: const MenuIcon(
                    icon: Icons.notifications_active_outlined,
                    color: AppColors.blue),
                title: const Text('Notifikasi bank'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const BankNotificationsScreen()));
                }),
          ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Keluar'),
              onTap: () {
                Navigator.pop(context);
                _confirmLogout();
              }),
        ]))),
        body: SafeArea(
          top: false,
          child: Row(
            children: [
              if (rail)
                NavigationRail(
                  backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                  selectedIndex: tabs.indexOf(_tab),
                  onDestinationSelected: select,
                  labelType: compact
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  destinations: [
                    for (final i in tabs)
                      NavigationRailDestination(
                        icon: Icon(_tabs[i].icon),
                        selectedIcon: Icon(_tabs[i].active),
                        label: Text(_tabs[i].label),
                      ),
                  ],
                ),
              Expanded(
                key: const ValueKey('content'),
                child: BalancePrivacy(
                    notifier: _hidden,
                    child: ContentWidth(
                        child: _route != null
                            ? KeyedSubtree(
                                key: ValueKey('$_route:$_dataKey'),
                                child: _routePage(_route!))
                            : IndexedStack(index: _tab, children: [
                                for (var i = 0; i < _tabs.length; i++)
                                  TickerMode(
                                      enabled: i == _tab,
                                      child: _pages[i] == null
                                          ? const SizedBox.shrink()
                                          : KeyedSubtree(
                                              key: ValueKey('$i:$_dataKey'),
                                              child: _pages[i]!))
                              ]))),
              ),
            ],
          ),
        ),
        bottomNavigationBar: !showNavigation || rail
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                    border: Border(
                        top:
                            BorderSide(color: Theme.of(context).dividerColor))),
                child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: kContentMaxWidth),
                        child: NavigationBar(
                            height: 76,
                            selectedIndex: tabs.indexOf(_tab),
                            labelBehavior: compact
                                ? NavigationDestinationLabelBehavior
                                    .onlyShowSelected
                                : NavigationDestinationLabelBehavior.alwaysShow,
                            onDestinationSelected: select,
                            destinations: [
                              for (final i in tabs)
                                NavigationDestination(
                                    icon: Icon(_tabs[i].icon),
                                    selectedIcon: Icon(_tabs[i].active),
                                    label: _tabs[i].label)
                            ])))),
      ),
    );
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Keluar dari iFintract?'),
                content: const Text(
                    'Anda perlu masuk kembali untuk membuka kantong.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Batal')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Keluar'))
                ]));
    if (ok == true && mounted) widget.onLogout();
  }
}

const _moreItems = [
  (
    route: 'kategori',
    label: 'Kategori',
    icon: Icons.category_rounded,
    color: AppColors.orange
  ),
  (
    route: 'users',
    label: 'Pengguna',
    icon: Icons.people_alt_rounded,
    color: AppColors.blue
  ),
  (
    route: 'pengaturan',
    label: 'Pengaturan',
    icon: Icons.tune_rounded,
    color: AppColors.green700
  ),
];

class _MoreScreen extends StatelessWidget {
  final ValueChanged<String> onOpen;
  final VoidCallback onLogout;
  const _MoreScreen({required this.onOpen, required this.onLogout});
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 28), children: [
        const PageHeader(title: 'Lainnya'),
        if (!canUseBankInbox &&
            !AccessStore.instance.can('ai') &&
            !_moreItems
                .any((item) => AccessStore.instance.canRoute(item.route)))
          const EmptyState(
            text: 'Belum ada menu yang bisa diakses.',
            hint: 'Hubungi pengelola akun untuk memeriksa izin Anda.',
          )
        else
          AppCard(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                if (canUseBankInbox)
                  ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      minLeadingWidth: 44,
                      horizontalTitleGap: 16,
                      leading: const MenuIcon(
                          icon: Icons.notifications_active_rounded,
                          color: AppColors.blue),
                      title: const Text('Notifikasi bank'),
                      subtitle: const Text('Draf OCTO & BCA'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const BankNotificationsScreen()))),
                for (final item in _moreItems
                    .where((i) => AccessStore.instance.canRoute(i.route)))
                  ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      minLeadingWidth: 44,
                      horizontalTitleGap: 16,
                      leading: MenuIcon(icon: item.icon, color: item.color),
                      title: Text(item.label),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => onOpen(item.route)),
                if (AccessStore.instance.can('ai'))
                  ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      minLeadingWidth: 44,
                      horizontalTitleGap: 16,
                      leading: const MenuIcon(
                        icon: Icons.chat_bubble_outline_rounded,
                        color: AppColors.green700,
                      ),
                      title: const Text('Tanya AI'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => const AiScreen()))),
              ])),
        const SizedBox(height: 20),
        OutlinedButton.icon(
            onPressed: onLogout,
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Keluar')),
      ]);
}
