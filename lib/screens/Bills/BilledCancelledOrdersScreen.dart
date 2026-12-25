// lib/screens/Bills/BilledCancelledOrdersScreen.dart
//
// ─────────────────────────────────────────────────────────────────────────────
// BILLS SCREEN — Billed Orders | Cancelled Orders
//
// Two tabs, both backed by the shared `StageOrdersTab` widget (same one used
// by Packing / Packing Approval / Delivery Grouping etc.) — only the
// `stageName` passed in changes:
//   • Billed Orders    → StageOrdersTab(stageName: 'Billed')
//   • Cancelled Orders → StageOrdersTab(stageName: 'Canceled')
//
// 'Billed' and 'Canceled' are existing stage values already recognised by
// get_orders_crossed_stage (see stage_orders_tab.dart's `stageColors` map),
// so no new API/backend work is needed here — this screen just wires the
// shared tab into a tabbed page like PackingScreen does.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../shared/stage_orders_tab.dart';

class BilledCancelledOrdersScreen extends StatefulWidget {
  const BilledCancelledOrdersScreen({super.key});

  @override
  State<BilledCancelledOrdersScreen> createState() =>
      _BilledCancelledOrdersScreenState();
}

class _BilledCancelledOrdersScreenState
    extends State<BilledCancelledOrdersScreen>
    with SingleTickerProviderStateMixin {
  // ── Design tokens (matches PackingScreen / StageOrdersTab) ──────────────
  static const Color _kBg = Color(0xFFF5F7FB);
  static const Color _kWhite = Color(0xFFFFFFFF);
  static const Color _kInk = Color(0xFF111318);
  static const Color _kSubtext = Color(0xFF6B7280);
  static const Color _kBorder = Color(0xFFE4E8F0);
  // Blue theme — same as Live Orders screen header (_accent / _accentDeep)
  static const Color _kPrimary = Color(0xFF3B6FFF);
  static const Color _kPrimaryDeep = Color(0xFF6C4EFF);

  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: const [
                  StageOrdersTab(stageName: 'Billed'),
                  StageOrdersTab(stageName: 'Canceled'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header: back arrow → gradient icon tile → title, with the tab bar
  // underneath. Same layout as PackingScreen's shared AppBar. ────────────
  Widget _buildAppBar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: const BoxDecoration(
            color: _kWhite,
            border: Border(bottom: BorderSide(color: _kBorder)),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: _kInk,
                  size: 24,
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.pop(context);
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_kPrimary, _kPrimaryDeep],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  size: 18,
                  color: _kWhite,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Bills',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _kInk,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          color: _kWhite,
          child: TabBar(
            controller: _tabController,
            labelColor: _kPrimary,
            unselectedLabelColor: _kSubtext,
            indicatorColor: _kPrimary,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            tabs: const [
              Tab(text: 'Billed Orders'),
              Tab(text: 'Cancelled Orders'),
            ],
          ),
        ),
      ],
    );
  }
}