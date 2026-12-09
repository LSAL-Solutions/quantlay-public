import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'what_if_controller.dart';

class RunProposal extends StatelessWidget {
  const RunProposal({super.key, required this.controller});
  final WhatIfController controller;
  @override
  Widget build(BuildContext context) => QColumn(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.snug,
    children: [
      Text('Run request · not submitted', style: context.qlType.finding),
      const Text(
        'This page never starts a run. This request keeps your matchup, '
        'conditions, data mappings and proposed changes ready for a separate run.',
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: controller.handoff()));
            if (context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Run proposal copied. No simulation was submitted.',
                  ),
                ),
              );
            }
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy run proposal'),
        ),
      ),
    ],
  );
}
