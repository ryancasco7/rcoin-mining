#!/usr/bin/env python3
"""
RCoin Mining - Scheduled Background Jobs

Run via cron, GitHub Actions, or a task scheduler:
  python scheduled_jobs.py --job all
  python scheduled_jobs.py --job mining
  python scheduled_jobs.py --job referrals
  python scheduled_jobs.py --job analytics

Requires:
  pip install supabase python-dotenv

Environment variables:
  SUPABASE_URL
  SUPABASE_SERVICE_ROLE_KEY
"""

import os
import sys
import json
import argparse
from datetime import datetime, timezone

try:
    from supabase import create_client, Client
    from dotenv import load_dotenv
except ImportError:
    print("Install dependencies: pip install supabase python-dotenv")
    sys.exit(1)

load_dotenv()

SUPABASE_URL = os.getenv("SUPABASE_URL")
SUPABASE_KEY = os.getenv("SUPABASE_SERVICE_ROLE_KEY")


def get_client() -> Client:
    if not SUPABASE_URL or not SUPABASE_KEY:
        raise ValueError("SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set")
    return create_client(SUPABASE_URL, SUPABASE_KEY)


def process_all_mining(sb: Client):
    """Process mining for all active users who haven't been calculated recently."""
    print(f"[{datetime.now(timezone.utc).isoformat()}] Processing mining for active users...")

    result = sb.table("profiles").select("id").eq("mining_status", "active").eq("user_status", "active").execute()
    users = result.data or []
    processed = 0
    total_mined = 0.0

    for user in users:
        try:
            rpc_result = sb.rpc("process_user_mining", {"p_user_id": user["id"]}).execute()
            data = rpc_result.data
            if data and isinstance(data, dict) and data.get("mined", 0) > 0:
                total_mined += float(data["mined"])
                processed += 1
        except Exception as e:
            print(f"  Error processing user {user['id']}: {e}")

    print(f"  Processed {processed} users, total mined: {total_mined:.4f} RC")
    return {"processed": processed, "total_mined": total_mined}


def check_referral_qualifications(sb: Client):
    """Check and qualify referrals that meet requirements."""
    print(f"[{datetime.now(timezone.utc).isoformat()}] Checking referral qualifications...")
    sb.rpc("check_referral_qualifications").execute()
    print("  Referral qualifications updated")


def pause_inactive_users(sb: Client):
    """Pause mining for users who haven't logged in within the daily window."""
    print(f"[{datetime.now(timezone.utc).isoformat()}] Checking inactive users...")

    settings = sb.table("system_settings").select("daily_login_hours").limit(1).execute()
    hours = settings.data[0]["daily_login_hours"] if settings.data else 24

    from datetime import timedelta
    cutoff = (datetime.now(timezone.utc) - timedelta(hours=hours)).isoformat()

    result = sb.table("profiles").select("id, username").eq("mining_status", "active").lt("last_login", cutoff).execute()

    for user in result.data or []:
        sb.table("profiles").update({"mining_status": "paused"}).eq("id", user["id"]).execute()
        sb.table("notifications").insert({
            "user_id": user["id"],
            "type": "mining_paused",
            "title": "Mining Paused",
            "message": "Your mining has been paused due to inactivity. Log in to resume."
        }).execute()
        print(f"  Paused mining for {user['username']}")

    print(f"  Paused {len(result.data or [])} inactive users")


def generate_analytics(sb: Client):
    """Generate and log platform analytics snapshot."""
    print(f"[{datetime.now(timezone.utc).isoformat()}] Generating analytics...")

    settings = sb.table("system_settings").select("*").limit(1).execute()
    users = sb.table("profiles").select("id", count="exact").execute()
    active = sb.table("profiles").select("id", count="exact").eq("mining_status", "active").execute()
    referrals = sb.table("referrals").select("id", count="exact").execute()

    analytics = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "total_users": users.count or 0,
        "active_miners": active.count or 0,
        "total_referrals": referrals.count or 0,
        "total_mined": settings.data[0]["total_mined"] if settings.data else 0,
        "total_supply": settings.data[0]["total_supply"] if settings.data else 0,
        "halving_stage": settings.data[0]["current_halving_stage"] if settings.data else 0,
    }

    sb.table("activity_logs").insert({
        "action": "analytics_snapshot",
        "details": analytics
    }).execute()

    print(f"  Analytics: {json.dumps(analytics, indent=2)}")
    return analytics


def deactivate_expired_events(sb: Client):
    """Deactivate events that have passed their end date."""
    print(f"[{datetime.now(timezone.utc).isoformat()}] Checking expired events...")
    now = datetime.now(timezone.utc).isoformat()

    result = sb.table("events").select("id, name").eq("is_active", True).lt("ends_at", now).execute()
    for event in result.data or []:
        sb.table("events").update({"is_active": False}).eq("id", event["id"]).execute()
        print(f"  Deactivated event: {event['name']}")


def main():
    parser = argparse.ArgumentParser(description="RCoin Mining Scheduled Jobs")
    parser.add_argument("--job", choices=["all", "mining", "referrals", "inactive", "analytics", "events"],
                        default="all", help="Job to run")
    args = parser.parse_args()

    sb = get_client()

    jobs = {
        "mining": [process_all_mining],
        "referrals": [check_referral_qualifications],
        "inactive": [pause_inactive_users],
        "analytics": [generate_analytics],
        "events": [deactivate_expired_events],
        "all": [process_all_mining, check_referral_qualifications, pause_inactive_users, deactivate_expired_events, generate_analytics],
    }

    for func in jobs[args.job]:
        try:
            func(sb)
        except Exception as e:
            print(f"Job {func.__name__} failed: {e}", file=sys.stderr)

    print("Done.")


if __name__ == "__main__":
    main()
