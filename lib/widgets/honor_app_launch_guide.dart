import 'package:flutter/material.dart';

import '../core/app_theme_tokens.dart';
import '../core/locale_text.dart';
import '../services/honor_power_service.dart';

/// Numbered steps for letting the app run on Honor and Huawei phones.
class HonorAppLaunchSteps extends StatelessWidget {
  const HonorAppLaunchSteps({super.key});

  @override
  Widget build(BuildContext context) {
    final steps = [
      context.tr(
        bn: 'Settings → Battery → App launch খুলুন।',
        en: 'Open Settings → Battery → App launch.',
      ),
      context.tr(
        bn: 'তালিকা থেকে JamaatTime খুঁজে পাশের সুইচটি বন্ধ করুন।',
        en: 'Find JamaatTime in the list and turn its switch off.',
      ),
      context.tr(
        bn: 'Auto-launch, Secondary launch ও Run in background — '
            'তিনটিই চালু করে OK চাপুন।',
        en: 'Turn on Auto-launch, Secondary launch and Run in background, '
            'then tap OK.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: AppColors.primaryGreen,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    steps[i],
                    style: const TextStyle(fontSize: 13.5, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> showHonorAppLaunchDialog(BuildContext context) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: const Icon(
        Icons.alarm_on,
        color: AppColors.primaryGreen,
        size: 32,
      ),
      title: Text(
        context.tr(
          bn: 'সময়মতো রিমাইন্ডার পেতে',
          en: 'Get reminders on time',
        ),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr(
              bn: 'চার্জে না থাকলে এই ফোন নামাজ ও জামাতের রিমাইন্ডার '
                  'দেরিতে দিতে পারে। এই সেটিংটি একবার বদলে নিন:',
              en: 'When it is not charging, this phone can delay prayer and '
                  'jamaat reminders. Change this setting once:',
            ),
            style: const TextStyle(fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          const HonorAppLaunchSteps(),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(context.tr(bn: 'পরে', en: 'Later')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primaryGreen,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            context.tr(bn: 'সেটিং খুলুন', en: 'Open settings'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );

  if (open == true) await HonorPowerService.openAppLaunchSettings();
}
