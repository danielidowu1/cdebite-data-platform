import sys

sys.path.append("src/load")
from snowflake_load import connect

COLUMNS = {
    "users": ["city", "account_status", "signup_at"],
    "restaurants": ["city", "cuisine_type", "is_active"],
    "orders": ["order_status", "promo_code", "placed_at", "delivered_at"],
    "payments": ["payment_method", "payment_status", "currency", "attempt_number"],
    "couriers": ["city", "vehicle_type"],
    "app_events": ["event_name", "device_platform", "city", "event_timestamp"],
    "driver_gps_pings": ["courier_status", "ping_timestamp"],
    "courier_shifts_incentives": ["city", "shift_start_ts", "base_hourly_rate", "peak_bonus_per_order"],
    "marketing_campaigns_promos": ["promo_code", "discount_type", "discount_value", "start_date", "target_city"],
    "restaurant_commission_contracts": ["commission_pct", "onboarding_fee", "effective_from", "effective_to"],
    "support_refunds_disputes": ["reason", "refund_amount", "status", "created_at"],
}

cursor = connect().cursor()

for table, columns in COLUMNS.items():
    print(f"\n=== {table}")
    for column in columns:
        cursor.execute(
            f"SELECT {column}, COUNT(*) FROM {table} GROUP BY 1 ORDER BY 2 DESC LIMIT 15"
        )
        values = [f"{value!r} ({count})" for value, count in cursor.fetchall()]
        print(f"  {column}: {', '.join(values)}")