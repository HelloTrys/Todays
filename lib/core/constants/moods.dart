import 'package:flutter/material.dart';

/// 8 种预设心情 + 柔和低饱和配色（需求文档 §五）。
///
/// 颜色值即日历着色与心情标签共用的唯一来源，
/// 日历颜色必须与心情记录保持一致。
class MoodDefinition {
  const MoodDefinition({
    required this.id,
    required this.name,
    required this.color,
    required this.icon,
  });

  final String id;
  final String name;
  final Color color;
  final IconData icon;
}

class Moods {
  Moods._();

  static const List<MoodDefinition> presets = [
    MoodDefinition(
        id: 'happy',
        name: '开心',
        color: Color(0xFFF2C94C),
        icon: Icons.sentiment_very_satisfied),
    MoodDefinition(
        id: 'calm',
        name: '平静',
        color: Color(0xFF7FB685),
        icon: Icons.sentiment_satisfied),
    MoodDefinition(
        id: 'neutral',
        name: '普通',
        color: Color(0xFF9AA0A6),
        icon: Icons.sentiment_neutral),
    MoodDefinition(
        id: 'sad',
        name: '难过',
        color: Color(0xFF7AA5D2),
        icon: Icons.sentiment_dissatisfied),
    MoodDefinition(
        id: 'anxious',
        name: '焦虑',
        color: Color(0xFFA78BDB),
        icon: Icons.sentiment_very_dissatisfied),
    MoodDefinition(
        id: 'angry',
        name: '生气',
        color: Color(0xFFE07856),
        icon: Icons.mood_bad),
    MoodDefinition(
        id: 'excited',
        name: '期待',
        color: Color(0xFFF2994A),
        icon: Icons.celebration),
    MoodDefinition(
        id: 'tired', name: '疲惫', color: Color(0xFF6B7280), icon: Icons.bedtime),
  ];

  static MoodDefinition? byId(String id) {
    for (final mood in presets) {
      if (mood.id == id) return mood;
    }
    return null;
  }

  /// 自定义心情的默认颜色（用户可在心情管理中修改）。
  static const Color customDefaultColor = Color(0xFF8E8E93);
}

/// 默认标签（需求文档 §七）。
class DefaultTags {
  DefaultTags._();
  static const List<String> names = ['学习', '生活', '朋友', '家庭', '旅行', '成长', '感悟'];
}

/// 设置键（app_settings 表的 key）。
class SettingKeys {
  SettingKeys._();
  static const String themeMode = 'theme_mode'; // system | light | dark
  static const String weekStartDay = 'week_start_day'; // 0=周日，1=周一
  static const String reminderEnabled = 'reminder_enabled';
  static const String reminderTime = 'reminder_time'; // HH:mm
  static const String reminderText = 'reminder_text';
  static const String appLockEnabled = 'app_lock_enabled';
  static const String appLockPinHash = 'app_lock_pin_hash';
  static const String appLockPinLength = 'app_lock_pin_length'; // PIN 位数
  static const String biometricEnabled = 'biometric_enabled';
  static const String language = 'language'; // system | zh | en
  // 订阅付费框架（见 infrastructure/subscription/entitlement.dart）
  static const String subTrialStartMs = 'sub_trial_start_ms'; // 试用开始时间
  static const String subLastSeenMs = 'sub_last_seen_ms'; // 见过的最大时间（防改表）
  static const String subPlan = 'sub_plan'; // monthly | yearly
  static const String subExpiryMs = 'sub_expiry_ms'; // 订阅到期（估算）
  static const String subPurchaseId = 'sub_purchase_id';
  static const String subDeveloperMode = 'sub_developer_mode'; // 开发者模式
  static const String subPaywallIntroSeen = 'sub_paywall_intro_seen';
  // 爱发电激活码（见 infrastructure/subscription/activation.dart）
  static const String subDeviceId = 'sub_device_id'; // 随机 UUID 设备标识
  static const String subActivationToken = 'sub_activation_token';
  static const String subActivationPlan = 'sub_activation_plan';
  static const String subActivationExpiryMs = 'sub_activation_expiry_ms';
  static const String subActivationCheckedMs =
      'sub_activation_checked_ms'; // 上次成功向后台核对状态的时间（节流）
  static const String subActivationExpiredConfirmed =
      'sub_activation_expired_confirmed'; // 后台已明确确认过期（不再宽限）
  static const String dismissedAnnouncementHash =
      'dismissed_announcement_hash'; // 已关闭公告的内容哈希
  static const String agreementVersion = 'agreement_version'; // 已同意协议版本
  static const String agreementAcceptedAtMs =
      'agreement_accepted_at_ms'; // 同意时间
  static const String expiryBannerDismissedDate =
      'expiry_banner_dismissed_date'; // 到期横幅关闭日期 yyyy-MM-dd
}
