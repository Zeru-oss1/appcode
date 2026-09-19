import os
from composio import ComposioToolSet, App

# Get API key from environment
api_key = os.getenv("COMPOSIO_API_KEY")
print(f"API Key found: {api_key[:10]}..." if api_key else "No API key found")

# Initialize Composio
toolset = ComposioToolSet(api_key=api_key)

# List available apps
print("\nComposio is working! Testing connection...")
print(f"Toolset initialized successfully")

# Try to get GitHub actions as a test
try:
    actions = toolset.get_actions(apps=[App.GITHUB])
    print(f"\nFound {len(actions)} GitHub actions available")
    print("✅ Composio is working correctly!")
except Exception as e:
    print(f"\n❌ Error: {e}")
