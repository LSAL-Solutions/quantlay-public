import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'conditioned_view.dart';

class InputProposalEditor extends StatefulWidget {
  const InputProposalEditor({
    super.key,
    required this.slot,
    required this.initialValue,
  });
  final WhatIfInputSlot slot;
  final String initialValue;
  @override
  State<InputProposalEditor> createState() => _InputProposalEditorState();
}

class _InputProposalEditorState extends State<InputProposalEditor> {
  late final input = TextEditingController(text: widget.initialValue);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.slot.label),
    content: SizedBox(
      width: 480,
      child: QColumn(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [
          Text(widget.slot.description, style: context.qlType.caption),
          TextField(
            controller: input,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            maxLength: 1200,
            decoration: const InputDecoration(
              labelText: 'Proposed input change',
            ),
          ),
          Text(
            'This is a proposal for a separate run. The saved forecast keeps its original inputs.',
            style: context.qlType.caption,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, ''),
        child: const Text('Use inherited'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, input.text),
        child: const Text('Keep proposal'),
      ),
    ],
  );
}
