import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/eco_page.dart';
import '../../../core/utils/paging.dart';
import '../../../core/widgets/eco_pagination.dart';
import '../../driver/models/garbage_truck.dart';
import '../../driver/models/truck_crew_role.dart';
import '../../fleet/services/fleet_service.dart';
import '../providers/auth_provider.dart';
import '../services/provisioning_service.dart';
import '../utils/validators.dart';
import '../widgets/password_strength.dart';

/// The crew account desk, shared by the two desks that hire the crew.
///
/// Iswim owns the fleet and creates driver, guide and its own colleague
/// logins. The barangay hires the guide who rides its trucks, so it may mint
/// driver and guide logins for the plates assigned to it — but never an Iswim
/// or City Hall login, which stay with the desks that own them.
///
/// Nobody signs themselves up for a crew account, and a truck is never left
/// without a driver, so a crew account must be tied to a plate before it can
/// be saved.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  final _search = TextEditingController();
  String _query = '';
  String _role = 'all';
  int _page = 0;
  int _pageSize = 10;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().currentUser;
    // Iswim owns the fleet and mints its own colleagues; the barangay hires
    // the crew, so it may create the truck guide and driver logins for its own
    // trucks. Neither desk can mint a City Hall login.
    final isBarangay = me?.role == UserRole.admin;
    final canManage = me?.role == UserRole.iswim || isBarangay;

    return EcoPageScaffold(
      eyebrow: isBarangay ? 'BARANGAY · ACCOUNTS' : 'ISWIM · ACCOUNTS',
      title: 'Accounts',
      subtitle: isBarangay
          ? 'Create the truck guide and driver logins for your barangay fleet. '
                'Iswim logins are minted by Iswim.'
          : 'Driver and guide logins are created here; nobody else can '
                'provision them.',
      onBack: () => ecoBack(context, isBarangay ? '/admin-dashboard' : '/iswim'),
      fab: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(context, !isBarangay),
              backgroundColor: AppColors.forest,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text(
                'Account',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: StreamBuilder<List<ProvisionedAccount>>(
        stream: ProvisioningService().watchAccounts(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _Message(
              text: 'Could not load the list.\n${snapshot.error}',
            );
          }
          final all = snapshot.data ?? const <ProvisionedAccount>[];
          if (all.isEmpty) {
            return const _Message(
              text: 'No accounts yet. Tap "Account" to create the first one.',
            );
          }
          final query = _query.trim().toLowerCase();
          final accounts = all
              .where((account) {
                if (_role != 'all' && account.role.name != _role) return false;
                if (query.isEmpty) return true;
                return account.name.toLowerCase().contains(query) ||
                    account.email.toLowerCase().contains(query);
              })
              .toList(growable: false);
          final page = clampPage(_page, accounts.length, _pageSize);
          final visible = pageSlice(accounts, page, _pageSize);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                child: EcoSearchField(
                  controller: _search,
                  hint: 'Search name, email or role',
                  onChanged: (value) => setState(() {
                    _query = value;
                    _page = 0;
                  }),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: SizedBox(
                  height: 32,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final option in const [
                        ('all', 'All'),
                        ('driver', 'Crew'),
                        ('iswim', 'Iswim'),
                        ('admin', 'Barangay'),
                        ('cityHall', 'City Hall'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(option.$2),
                            selected: _role == option.$1,
                            onSelected: (_) => setState(() {
                              _role = option.$1;
                              _page = 0;
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: accounts.isEmpty
                    ? const _Message(text: 'No accounts match this filter.')
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        children: [
                          for (final account in visible) ...[
                            _AccountTile(
                              account: account,
                              canManage: canManage,
                              onTap: () => _openActions(context, account),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: EcoPaginationBar(
                  page: page,
                  pageSize: _pageSize,
                  total: accounts.length,
                  onPageChanged: (value) => setState(() => _page = value),
                  onPageSizeChanged: (value) => setState(() {
                    _pageSize = value;
                    _page = 0;
                  }),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openForm(BuildContext context, bool allowIswim) async {
    final handover = await showModalBottomSheet<_Handover>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AccountForm(allowIswim: allowIswim),
    );
    if (handover == null || !context.mounted) return;
    await _showHandover(context, handover);
  }

  /// The password is shown once: Firebase keeps only a hash, so this dialog is
  /// the only chance to write it down.
  Future<void> _showHandover(BuildContext context, _Handover handover) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.creamBright,
        title: const Text(
          'Account created',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.forest,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Show this to the crew now — it cannot be shown again. '
              'Once they sign in, they can change it in their profile.',
              style: TextStyle(
                fontSize: 10,
                height: 1.5,
                color: AppColors.inkMuted,
              ),
            ),
            const SizedBox(height: 12),
            _HandoverRow(label: 'Email', value: handover.email),
            const SizedBox(height: 6),
            _HandoverRow(label: 'Password', value: handover.password),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _openActions(BuildContext context, ProvisionedAccount account) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ActionsSheet(account: account),
    );
  }
}

/// The email and password to hand over. Lives only in memory: the sheet pops
/// with it, the caller shows it once, and it is gone.
class _Handover {
  const _Handover({required this.email, required this.password});

  final String email;
  final String password;
}

class _Message extends StatelessWidget {
  const _Message({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 60),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 10.5,
          height: 1.6,
          color: AppColors.inkMuted,
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.canManage,
    required this.onTap,
  });

  final ProvisionedAccount account;
  final bool canManage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final crew = account.crewRole?.label;
    final subtitle = [
      account.role.label,
      if (crew != null) crew,
      account.email,
    ].join(' · ');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: canManage ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.sage),
          ),
          child: Row(
            children: [
              Container(
                height: 36,
                width: 36,
                decoration: const BoxDecoration(
                  color: AppColors.cream,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _iconFor(account.role),
                  size: 17,
                  color: AppColors.forest,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (!account.isActive)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'suspended',
                    style: TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.error,
                    ),
                  ),
                )
              else if (account.role == UserRole.driver &&
                  (account.truckId == null || account.truckId!.isEmpty))
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'no truck',
                    style: TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warning,
                    ),
                  ),
                ),
              if (canManage)
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.moss,
                ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(UserRole role) => switch (role) {
    UserRole.cityHall => Icons.account_balance_rounded,
    UserRole.iswim => Icons.business_center_rounded,
    UserRole.admin => Icons.shield_outlined,
    UserRole.driver => Icons.local_shipping_rounded,
    UserRole.user => Icons.person_outline_rounded,
    UserRole.districtOfficer => Icons.support_agent_rounded,
  };
}

/// Reset the password, or freeze the login.
class _ActionsSheet extends StatefulWidget {
  const _ActionsSheet({required this.account});

  final ProvisionedAccount account;

  @override
  State<_ActionsSheet> createState() => _ActionsSheetState();
}

class _ActionsSheetState extends State<_ActionsSheet> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(done), backgroundColor: AppColors.forest),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
      decoration: const BoxDecoration(
        color: AppColors.creamBright,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              height: 4,
              width: 40,
              decoration: BoxDecoration(
                color: AppColors.sage,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            account.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.forest,
            ),
          ),
          Text(
            account.email,
            style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
          ),
          const SizedBox(height: 16),
          _Action(
            icon: Icons.lock_reset_rounded,
            label: 'Send a password reset',
            detail: 'Email from Firebase',
            onTap: _busy
                ? null
                : () => _run(
                    () => ProvisioningService().resetPassword(account.email),
                    'Reset email sent to ${account.email}',
                  ),
          ),
          const SizedBox(height: 8),
          _Action(
            icon: account.isActive
                ? Icons.block_rounded
                : Icons.play_circle_outline_rounded,
            label: account.isActive ? 'Suspend access' : 'Restore access',
            detail: account.isActive
                ? 'Can no longer sign in'
                : 'Can sign in again',
            danger: account.isActive,
            onTap: _busy
                ? null
                : () => _run(
                    () => ProvisioningService().setActive(
                      account.uid,
                      !account.isActive,
                    ),
                    account.isActive
                        ? '${account.name} is now suspended'
                        : '${account.name} is active again',
                  ),
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tint = danger ? AppColors.error : AppColors.forest;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.sage),
          ),
          child: Row(
            children: [
              Icon(icon, size: 17, color: tint),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: tint,
                      ),
                    ),
                    Text(
                      detail,
                      style: const TextStyle(
                        fontSize: 9,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the desk is creating. Iswim manages both its own logins and the
/// crew accounts; City Hall only sees the crew options.
enum _AccountKind { driver, guide, iswim }

/// The form the desk fills in. It only makes **crew** accounts: Iswim and City
/// Hall are separate accounts that already exist, so a driver and his truck is
/// the only thing left to provision.
class _AccountForm extends StatefulWidget {
  const _AccountForm({required this.allowIswim});

  final bool allowIswim;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();

  _AccountKind _kind = _AccountKind.driver;
  GarbageTruck? _truck;
  bool _busy = false;
  bool _showPassword = false;
  List<GarbageTruck> _trucks = const [];

  @override
  void initState() {
    super.initState();
    _password.text = _suggestPassword();
    FleetService()
        .watchTrucks()
        .first
        .then((trucks) {
          if (!mounted) return;
          setState(() {
            _trucks = trucks;
            // A plate without a login is the one that needs this account.
            _truck = trucks.cast<GarbageTruck?>().firstWhere(
              (t) => t?.driverAccountId == null || t?.driverAccountId == '',
              orElse: () => trucks.isEmpty ? null : trucks.first,
            );
          });
        })
        .catchError((Object _) {
          // Offline: the form still opens, the truck list just stays empty and
          // the dropdown validator asks for one.
        });
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  /// `Eco-` plus six digits: easy to read aloud on a phone call, still not a
  /// word anybody guesses.
  String _suggestPassword() {
    final random = Random.secure();
    final digits = List.generate(6, (_) => random.nextInt(10)).join();
    return 'Eco-$digits!';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final isIswim = _kind == _AccountKind.iswim;
      await ProvisioningService().create(
        ProvisionRequest(
          name: _name.text,
          email: _email.text,
          password: _password.text,
          role: isIswim ? UserRole.iswim : UserRole.driver,
          crewRole: _kind == _AccountKind.guide
              ? TruckCrewRole.guide
              : TruckCrewRole.driver,
          truckId: isIswim ? null : _truck?.id,
          phone: _phone.text,
        ),
      );
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(_Handover(email: _email.text.trim(), password: _password.text));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: 20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.creamBright,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  height: 4,
                  width: 40,
                  decoration: BoxDecoration(
                    color: AppColors.sage,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'New account',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.forest,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.allowIswim
                    ? 'Create a driver, a truck guide, or another Iswim login. '
                          'City Hall accounts are never created here.'
                    : 'Only Driver and Truck Guide accounts are created here. '
                          'Iswim manages its own logins.',
                style: const TextStyle(
                  fontSize: 9,
                  height: 1.45,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  isDense: true,
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'ramon.ecoconnect@gmail.com',
                  isDense: true,
                ),
                validator: (value) {
                  final email = (value ?? '').trim();
                  if (email.isEmpty) return 'Enter an email';
                  if (!email.contains('@') || !email.contains('.')) {
                    return 'Invalid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Mobile number (optional)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: !_showPassword,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Password',
                  isDense: true,
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 17,
                        ),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                      ),
                      IconButton(
                        tooltip: 'Copy password',
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _password.text),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                content: Text('Password copied'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                        },
                      ),
                      IconButton(
                        tooltip: 'Generate a password',
                        icon: const Icon(Icons.casino_outlined, size: 17),
                        onPressed: () =>
                            setState(() => _password.text = _suggestPassword()),
                      ),
                    ],
                  ),
                ),
                validator: Validators.validatePasswordStrength,
              ),
              const SizedBox(height: 8),
              PasswordStrengthChecklist(password: _password.text),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                children: [
                  for (final kind in _AccountKind.values)
                    if (kind != _AccountKind.iswim || widget.allowIswim)
                      ChoiceChip(
                        label: Text(switch (kind) {
                          _AccountKind.driver => 'Driver',
                          _AccountKind.guide => 'Truck guide',
                          _AccountKind.iswim => 'Iswim account',
                        }),
                        selected: _kind == kind,
                        onSelected: (_) => setState(() => _kind = kind),
                      ),
                ],
              ),
              if (_kind != _AccountKind.iswim) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<GarbageTruck>(
                  initialValue: _truck,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Assigned truck',
                    isDense: true,
                  ),
                  items: [
                    for (final truck in _trucks)
                      DropdownMenuItem(
                        value: truck,
                        child: Text(
                          '${truck.plateNumber} · ${truck.wheelerLabel}'
                          '${truck.driverAccountId == null ? ' · no login' : ''}',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _truck = value),
                  validator: (value) => value == null ? 'Select a truck' : null,
                ),
                const SizedBox(height: 6),
                const Text(
                  'This truck opens first on their dashboard when they sign in.',
                  style: TextStyle(fontSize: 8.5, color: AppColors.inkMuted),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 46,
                child: FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: _busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(switch (_kind) {
                          _AccountKind.driver => 'Create driver account',
                          _AccountKind.guide => 'Create guide account',
                          _AccountKind.iswim => 'Create Iswim account',
                        }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HandoverRow extends StatelessWidget {
  const _HandoverRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.sage),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.inkMuted,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.forest,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                tooltip: 'Copy $label',
                icon: const Icon(
                  Icons.copy_rounded,
                  size: 15,
                  color: AppColors.forest,
                ),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: value));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text('$label copied'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
