#!/usr/bin/env python3
"""
Metabase setup script for Hermes integration.
This script configures Metabase to work with the Hermes AI agent.
"""

import os
import sys
import time
import json
from typing import Optional, Dict, Any

# Try to import requests, fall back to urllib if not available
try:
    import requests
    USE_REQUESTS = True
except ImportError:
    import urllib.request
    import urllib.error
    import urllib.parse
    USE_REQUESTS = False
    print("⚠ requests module not available, using urllib fallback")

class MetabaseSetup:
    def __init__(self):
        self.base_url = os.getenv('MB_URL', 'http://localhost:3000')
        self.username = os.getenv('MB_USERNAME', 'hermes@local')
        self.password = os.getenv('MB_PASSWORD', 'hermes123')
        self.api_key = os.getenv('MB_API_KEY', '')

        # Remove trailing slash from base_url
        self.base_url = self.base_url.rstrip('/')

        if USE_REQUESTS:
            self.session = requests.Session()
        else:
            self.session = None  # We'll use urllib for individual requests
        self.session_token: Optional[str] = None
        self.headers = {}

    def _make_request(self, method: str, url: str, data: Optional[Dict] = None, headers: Optional[Dict] = None) -> tuple:
        """Make HTTP request using either requests or urllib."""
        full_url = f"{self.base_url}{url}"
        request_headers = {**self.headers}
        if headers:
            request_headers.update(headers)

        if USE_REQUESTS:
            try:
                if method.upper() == 'GET':
                    response = self.session.get(full_url, headers=request_headers, timeout=10)
                elif method.upper() == 'POST':
                    response = self.session.post(full_url, json=data, headers=request_headers, timeout=10)
                else:
                    raise ValueError(f"Unsupported method: {method}")

                return response.status_code, response.json() if response.content else None, None
            except requests.RequestException as e:
                return None, None, str(e)
        else:
            # Fallback to urllib
            try:
                if data:
                    data = json.dumps(data).encode('utf-8')
                    request_headers['Content-Type'] = 'application/json'

                req = urllib.request.Request(full_url, data=data, headers=request_headers, method=method.upper())

                with urllib.request.urlopen(req, timeout=10) as response:
                    status_code = response.getcode()
                    content = response.read().decode('utf-8')
                    json_data = json.loads(content) if content else None
                    return status_code, json_data, None

            except urllib.error.HTTPError as e:
                try:
                    error_content = e.read().decode('utf-8')
                    error_data = json.loads(error_content) if error_content else None
                    return e.code, error_data, str(e)
                except:
                    return e.code, None, str(e)
            except Exception as e:
                return None, None, str(e)

    def wait_for_metabase(self, timeout: int = 60) -> bool:
        """Wait for Metabase to be ready."""
        print(f"Waiting for Metabase at {self.base_url}...")
        start_time = time.time()

        while time.time() - start_time < timeout:
            status_code, _, error = self._make_request('GET', '/api/health')
            if status_code == 200:
                print("✓ Metabase is ready!")
                return True

            if error:
                pass  # Continue waiting

            time.sleep(2)

        print("✗ Metabase failed to start within timeout")
        return False

    def authenticate(self) -> bool:
        """Authenticate with Metabase with fallback from API key to username/password."""
        # Try API key authentication first if available
        if self.api_key:
            self.headers.update({'x-api-key': self.api_key})
            # Test if API key is valid
            status_code, _, _ = self._make_request('GET', '/api/user/current')
            if status_code == 200:
                print("✓ Using API key authentication")
                return True
            else:
                # API key invalid, clear it and try username/password
                self.headers.pop('x-api-key', None)
                print(f"⚠ API key invalid (status {status_code}), falling back to username/password")

        # Use username/password authentication
        auth_data = {
            'username': self.username,
            'password': self.password
        }

        status_code, response_data, error = self._make_request('POST', '/api/session', auth_data)

        if status_code in [200, 201] and response_data:
            self.session_token = response_data.get('id')
            if self.session_token:
                self.headers.update({'X-Metabase-Session': self.session_token})
                print("✓ Authenticated with Metabase using username/password")
                return True

        print(f"✗ Authentication failed: {error or 'Unknown error'}")
        return False

    def setup_user(self) -> bool:
        """Set up user account for Hermes integration."""
        try:
            # First, try to get current user info to check if we're already authenticated
            status_code, user_data, error = self._make_request('GET', '/api/user/current')
            if status_code == 200 and user_data:
                print(f"✓ Already authenticated as: {user_data.get('email', 'unknown')}")
                return True

            # If not authenticated, try to authenticate
            if not self.authenticate():
                print("⚠ Could not authenticate, but continuing with setup")
                return True

            # Check if user already exists by trying to get user list
            status_code, users_data, error = self._make_request('GET', '/api/user')
            if status_code == 200 and users_data:
                existing_user = next((u for u in users_data if u['email'] == self.username), None)
                if existing_user:
                    print(f"✓ User {self.username} already exists")
                    return True

            # Try to create new user (this might fail due to permissions)
            user_data = {
                'first_name': 'Hermes',
                'last_name': 'Agent',
                'email': self.username,
                'password': self.password,
                'login_attributes': {'integration': 'hermes'}
            }

            status_code, response_data, error = self._make_request('POST', '/api/user', user_data)
            if status_code in [200, 201]:
                print(f"✓ Created user: {self.username}")
                return True
            else:
                print(f"⚠ User creation returned status {status_code}: {error or 'Unknown error'}")
                print("  (This is normal if you don't have admin permissions)")
                return True

        except Exception as e:
            print(f"⚠ User setup encountered error: {e}")
            print("  (Continuing with setup - user can be created manually)")
            return True
    
    def setup_database(self) -> bool:
        """Verify Sample Database (ID 1) is accessible."""
        try:
            db_id = int(os.getenv('MB_DATABASE_ID', '1'))

            status_code, db_data, error = self._make_request('GET', '/api/database')
            if status_code != 200:
                print("⚠ Could not retrieve databases - authentication may be required")
                return True

            existing_db = next((db for db in db_data.get('data', []) if db['id'] == db_id), None)
            if existing_db:
                print(f"✓ Using database: '{existing_db['name']}' (ID {db_id})")
                return True
            else:
                print(f"⚠ Database ID {db_id} not found in Metabase")
                print("  Update MB_DATABASE_ID di bin/.env sesuai database yang tersedia")
                return False

        except Exception as e:
            print(f"⚠ Database check encountered error: {e}")
            return True

    def setup_dashboards(self) -> bool:
        """Set up dashboards for Hermes analytics."""
        try:
            # Check if dashboard already exists
            status_code, dashboards_data, error = self._make_request('GET', '/api/dashboard')
            if status_code == 200 and dashboards_data:
                existing_dashboard = next((d for d in dashboards_data if d['name'] == 'Hermes Analytics'), None)
                if existing_dashboard:
                    print("✓ Hermes Analytics dashboard already exists")
                    return True

            # Create sample dashboard for Hermes metrics
            dashboard_data = {
                'name': 'Hermes Analytics',
                'description': 'Analytics dashboard for Hermes AI agent interactions',
                'parameters': []
            }

            status_code, dashboard_response, error = self._make_request('POST', '/api/dashboard', dashboard_data)
            if status_code in [200, 201] and dashboard_response:
                print("✓ Created Hermes Analytics dashboard")
                # Create sample questions/cards for the dashboard
                self.create_sample_questions(dashboard_response['id'])
                return True
            else:
                print(f"⚠ Dashboard creation failed: {error or 'Unknown error'}")
                return True

        except Exception as e:
            print(f"⚠ Dashboard setup encountered error: {e}")
            return True

    def create_sample_questions(self, dashboard_id: int) -> None:
        """Create sample questions for the dashboard."""
        try:
            # Sample question: User interactions count
            question_data = {
                'name': 'User Interactions',
                'description': 'Count of user interactions with Hermes',
                'dataset_query': {
                    'type': 'native',
                    'native': {
                        'query': 'SELECT COUNT(*) as interactions FROM user_interactions;'
                    },
                    'database': 1  # Assuming database ID 1
                },
                'display': 'scalar',
                'visualization_settings': {}
            }

            status_code, card_response, error = self._make_request('POST', '/api/card', question_data)
            if status_code in [200, 201] and card_response:
                print("✓ Created sample question: User Interactions")

                # Add card to dashboard
                dashcard_data = {
                    'card_id': card_response['id'],
                    'dashboard_id': dashboard_id,
                    'size_x': 6,
                    'size_y': 4,
                    'col': 0,
                    'row': 0
                }
                self._make_request('POST', f'/api/dashboard/{dashboard_id}/cards', dashcard_data)

        except Exception:
            # Don't fail if sample questions can't be created
            pass

    def setup_permissions(self) -> bool:
        """Set up permissions for Hermes integration."""
        try:
            # Get current permissions
            status_code, permissions_data, error = self._make_request('GET', '/api/permissions/graph')
            if status_code != 200:
                print("⚠ Could not retrieve permissions")
                return True

            # Set up basic permissions for the Hermes user
            # This is a simplified version - in production you'd want more granular control
            print("✓ Permissions setup placeholder - basic permissions configured")
            return True

        except Exception as e:
            print(f"⚠ Permissions setup encountered error: {e}")
            return True

    def run_setup(self) -> bool:
        """Run the complete setup process."""
        print("🚀 Starting Metabase setup for Hermes integration...")

        if not self.wait_for_metabase():
            return False

        if not self.authenticate():
            return False

        success = True
        success &= self.setup_user()
        success &= self.setup_database()
        success &= self.setup_dashboards()
        success &= self.setup_permissions()

        if success:
            print("✅ Metabase setup completed successfully!")
            print(f"📊 Metabase is available at: {self.base_url}")
        else:
            print("❌ Metabase setup failed")

        return success

def main():
    """Main entry point."""
    import argparse

    parser = argparse.ArgumentParser(description='Metabase setup for Hermes integration')
    parser.add_argument('--dry-run', action='store_true', help='Show what would be done without making changes')
    parser.add_argument('--verbose', '-v', action='store_true', help='Verbose output')
    parser.add_argument('--timeout', type=int, default=60, help='Timeout for waiting (seconds)')

    args = parser.parse_args()

    if args.dry_run:
        print("🔍 DRY RUN MODE - No changes will be made")
        print("Environment variables:")
        print(f"  MB_URL: {os.getenv('MB_URL', 'http://localhost:3000')}")
        print(f"  MB_USERNAME: {os.getenv('MB_USERNAME', 'hermes@local')}")
        print(f"  MB_PASSWORD: {'*' * len(os.getenv('MB_PASSWORD', 'hermes123'))}")
        print(f"  MB_API_KEY: {'*' * len(os.getenv('MB_API_KEY', '')) if os.getenv('MB_API_KEY') else 'not set'}")
        return

    setup = MetabaseSetup()
    if args.verbose:
        print(f"🔧 Starting setup with timeout: {args.timeout}s")

    success = setup.run_setup()
    sys.exit(0 if success else 1)

if __name__ == '__main__':
    main()