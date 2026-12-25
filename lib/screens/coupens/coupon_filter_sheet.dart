// lib/screens/coupons/coupon_filter_sheet.dart
import 'package:flutter/material.dart';
import 'coupon_common.dart';

typedef CouponFilter =
    ({String status, String active, String userId, String userName});
typedef CouponUser = ({String id, String name});

const _gradient = LinearGradient(colors: [CP.accent, Color(0xFF6C4EFF)]);

Future<CouponFilter?> showCouponFilterSheet(
  BuildContext context, {
  required CouponFilter current,
  required Future<List<CouponUser>> Function() loadUsers,
}) => showModalBottomSheet<CouponFilter>(
  context: context,
  isScrollControlled: true,
  backgroundColor: CP.white,
  showDragHandle: true,
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _FilterSheet(current, loadUsers),
);

class _FilterSheet extends StatefulWidget {
  final CouponFilter current;
  final Future<List<CouponUser>> Function() loadUsers;
  const _FilterSheet(this.current, this.loadUsers);

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  static const _tabs = ['Coupon Status', 'Campaign', 'Customer'];
  late String _status = widget.current.status;
  late String _active = widget.current.active;
  late String _userId = widget.current.userId;
  late String _userName = widget.current.userName;
  late Future<List<CouponUser>> _users = widget.loadUsers();
  int _tab = 0;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final free = media.size.height - media.viewInsets.bottom - 60;
    final height = (media.size.height * 0.75).clamp(0.0, free);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: _gradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: CP.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('Filter Coupons', style: CP.text(17, FontWeight.w800)),
                ],
              ),
            ),
            const Divider(height: 1, color: CP.border),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 136,
                    child: ColoredBox(
                      color: CP.surface,
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          for (var i = 0; i < _tabs.length; i++) _tabTile(i),
                        ],
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1, color: CP.border),
                  Expanded(child: _options()),
                ],
              ),
            ),
            const Divider(height: 1, color: CP.border),
            _footer(),
          ],
        ),
      ),
    );
  }

  Widget _tabTile(int i) {
    final on = _tab == i;
    return Material(
      color: on ? CP.accent : Colors.transparent,
      child: InkWell(
        onTap: () {
          FocusScope.of(context).unfocus();
          setState(() {
            _tab = i;
            _query = '';
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 17),
          child: Text(
            _tabs[i],
            style: CP.text(
              13,
              on ? FontWeight.w800 : FontWeight.w500,
              on ? CP.white : CP.ink,
            ),
          ),
        ),
      ),
    );
  }

  Widget _options() {
    if (_tab == 0) {
      return _list(
        {'': 'All', for (final e in CP.statuses.entries) e.key: e.value.$1},
        _status,
        (v) => _status = v,
      );
    }
    if (_tab == 1) {
      return _list(
        const {'': 'All', 'true': 'Active', 'false': 'Inactive'},
        _active,
        (v) => _active = v,
      );
    }
    return _customers();
  }

  Widget _list(
    Map<String, String> options,
    String selected,
    ValueChanged<String> pick,
  ) => ListView(
    padding: const EdgeInsets.symmetric(vertical: 4),
    children: [
      for (final o in options.entries)
        _option(o.value, selected == o.key, () => setState(() => pick(o.key))),
    ],
  );

  Widget _customers() => FutureBuilder<List<CouponUser>>(
    future: _users,
    builder: (_, snap) {
      if (snap.connectionState != ConnectionState.done) return CP.spinner;
      if (snap.hasError) {
        return CP.message(
          Icons.error_outline_rounded,
          'Could not load',
          'Please try again.',
          onRetry:
              () => setState(() {
                _users = widget.loadUsers();
              }),
        );
      }
      final q = _query.trim().toLowerCase();
      final users = <CouponUser>[
        if (q.isEmpty) (id: '', name: 'All customers'),
        ...snap.data!.where(
          (u) =>
              u.name.toLowerCase().contains(q) ||
              u.id.toLowerCase().contains(q),
        ),
      ];
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              style: CP.text(13),
              decoration: InputDecoration(
                hintText: 'Search name or ID',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                filled: true,
                fillColor: CP.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child:
                users.isEmpty
                    ? Center(
                      child: Text('No customers found', style: CP.text(12.5)),
                    )
                    : ListView.builder(
                      itemCount: users.length,
                      itemBuilder: (_, i) {
                        final u = users[i];
                        return _option(
                          u.name,
                          _userId == u.id,
                          () => setState(() {
                            _userId = u.id;
                            _userName = u.id.isEmpty ? '' : u.name;
                          }),
                          hint:
                              u.id.length > 5
                                  ? u.id.substring(5)
                                  : u.id, // display only
                        );
                      },
                    ),
          ),
        ],
      );
    },
  );

  Widget _option(
    String label,
    bool on,
    VoidCallback onTap, {
    String hint = '',
  }) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(15, 10, 14, 10),
      decoration: BoxDecoration(
        color: on ? CP.accentSoft : null,
        border: Border(
          left: BorderSide(
            width: 3,
            color: on ? CP.accent : Colors.transparent,
          ),
          bottom: const BorderSide(color: CP.surface),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: CP.text(
                    13,
                    on ? FontWeight.w800 : FontWeight.w500,
                    on ? CP.accent : CP.ink,
                  ),
                ),
                if (hint.isNotEmpty)
                  Text(
                    hint,
                    style: CP.text(10.5, FontWeight.w500, CP.inkLight),
                  ),
              ],
            ),
          ),
          if (on)
            const Icon(Icons.check_circle_rounded, size: 20, color: CP.accent),
        ],
      ),
    ),
  );

  Widget _footer() => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: CP.text(14, FontWeight.w700, CP.inkLight),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: _gradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: CP.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 16,
                ),
              ),
              onPressed:
                  () => Navigator.pop<CouponFilter>(context, (
                    status: _status,
                    active: _active,
                    userId: _userId,
                    userName: _userName,
                  )),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text(
                'Apply Filters',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
