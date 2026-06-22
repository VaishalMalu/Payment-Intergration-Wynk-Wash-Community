/// Plan types for WynkWash Community.
/// - basic: ₹6,000/month (trial ₹3,000) — alternate day wash, no slot/day preference
/// - pro:   ₹6,000/month — 3x/week with slot & day preference (COMING SOON)
enum PlanType { basic, pro }

extension PlanTypeX on PlanType {
  String get value {
    switch (this) {
      case PlanType.basic: return 'basic';
      case PlanType.pro:   return 'pro';
    }
  }

  String get displayName {
    switch (this) {
      case PlanType.basic: return 'WynkWash Basic';
      case PlanType.pro:   return 'WynkWash Pro';
    }
  }

  String get tagline {
    switch (this) {
      case PlanType.basic: return 'Alternate day wash · No timing preference';
      case PlanType.pro:   return 'Professional car wash · 3 days a week';
    }
  }

  /// Wash every other day (day 1, day 3, day 5, …)
  int get washIntervalDays => 2;

  /// Basic plan has no slot/day selection — coordinator assigns sessions
  bool get hasSlotSelection {
    switch (this) {
      case PlanType.basic: return false;
      case PlanType.pro:   return true;
    }
  }

  bool get isComingSoon {
    switch (this) {
      case PlanType.basic: return false;
      case PlanType.pro:   return true;
    }
  }

  static PlanType fromString(String s) {
    switch (s) {
      case 'basic': return PlanType.basic;
      default:      return PlanType.pro;
    }
  }
}

/// Fallback pricing in paise (₹1 = 100 paise).
/// Source of truth is the subscription_plans DB table.
/// These are used only when DB is unreachable.
class PricingConfig {
  // Basic plan — ₹6,000/month, trial 50% off = ₹3,000
  static const int basicMonthlyOriginal = 600000;  // ₹6,000
  static const int basicMonthlyTrial    = 300000;  // ₹3,000 (50% off)

  // Pro plan (coming soon)
  static const int proMonthly    = 300000;  // ₹3,000 (trial 50% off ₹6,000)
  static const int proHalfYearly = 3000000; // ₹30,000

  static int getPrice(PlanType type, int months) {
    switch (type) {
      case PlanType.basic:
        return months == 1 ? basicMonthlyTrial : basicMonthlyOriginal * months;
      case PlanType.pro:
        switch (months) {
          case 1:  return proMonthly;
          case 6:  return proHalfYearly;
          default: return 600000 * months;
        }
    }
  }

  static int getOriginalPrice(PlanType type, int months) => 600000 * months;

  static int getSavings(PlanType type, int months) =>
      getOriginalPrice(type, months) - getPrice(type, months);

  static int totalWashes(PlanType type, int months) =>
      (months * 30 / type.washIntervalDays).floor();

  static String planLabel(PlanType type, int months) {
    switch (months) {
      case 1:  return 'Monthly';
      case 6:  return '6 Months';
      default: return '$months Months';
    }
  }
}
