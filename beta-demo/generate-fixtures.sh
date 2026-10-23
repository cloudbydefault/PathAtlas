#!/usr/bin/env bash
# Fictional demo filesystem for PathAtlas beta screenshots (no real user data).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FIX="${ROOT}/beta-demo/fixtures"
DEMO="${FIX}/DemoWorkspace"

rm -rf "$DEMO"
mkdir -p \
  "${DEMO}/DemoProjects/AtlasWebsite/public" \
  "${DEMO}/DemoProjects/AtlasWebsite/src/components" \
  "${DEMO}/DemoProjects/PhotoLibrary/2025/Events" \
  "${DEMO}/DemoProjects/AutomationScripts/deploy" \
  "${DEMO}/DemoDocuments/Invoices/2025-Q4" \
  "${DEMO}/DemoDocuments/Contracts/vendor" \
  "${DEMO}/DemoBackups/Archive-2025" \
  "${DEMO}/DemoBackups/Archive-2026"

cat > "${DEMO}/DemoProjects/AtlasWebsite/README.md" <<'EOF'
# Atlas Website (demo)

Fictional static site project for PathAtlas marketing screenshots.
EOF

cat > "${DEMO}/DemoProjects/AtlasWebsite/public/index.html" <<'EOF'
<!DOCTYPE html>
<html lang="en"><head><title>Atlas Demo</title></head>
<body><h1>Demo landing page</h1></body></html>
EOF

cat > "${DEMO}/DemoProjects/AtlasWebsite/src/components/Hero.swift" <<'EOF'
// Demo SwiftUI snippet (not a real app target)
struct HeroView: View { var body: some View { Text("Explore folders with clarity") } }
EOF

cat > "${DEMO}/DemoProjects/AtlasWebsite/package.json" <<'EOF'
{"name":"atlas-website-demo","private":true,"version":"0.0.0-demo"}
EOF

printf '%s\n' "Demo event photo metadata only" > "${DEMO}/DemoProjects/PhotoLibrary/2025/Events/summit-notes.txt"
cp "${DEMO}/DemoProjects/PhotoLibrary/2025/Events/summit-notes.txt" \
  "${DEMO}/DemoProjects/PhotoLibrary/2025/Events/placeholder-readme.txt"

cat > "${DEMO}/DemoProjects/AutomationScripts/deploy/sync-demo.sh" <<'EOF'
#!/bin/sh
echo "Demo deploy script — fictional"
EOF
chmod +x "${DEMO}/DemoProjects/AutomationScripts/deploy/sync-demo.sh"

cat > "${DEMO}/DemoDocuments/Invoices/2025-Q4/INV-2048-acme-demo.txt" <<'EOF'
Invoice INV-2048 (fictional)
Vendor: Acme Demo Supplies
Amount: USD 1,280.00
EOF

cat > "${DEMO}/DemoDocuments/Contracts/vendor/msa-demo-2025.txt" <<'EOF'
Master Services Agreement (demo text)
Parties: Example Corp & Demo Vendor LLC
EOF

mkdir -p "${DEMO}/DemoBackups/Archive-2025/config"
echo '{"demo":true,"label":"Archive 2025"}' > "${DEMO}/DemoBackups/Archive-2025/config/settings.json"
echo "Legacy tarball placeholder" > "${DEMO}/DemoBackups/Archive-2025/backup-manifest.txt"

mkdir -p "${DEMO}/DemoBackups/Archive-2026/config"
echo '{"demo":true,"label":"Archive 2026"}' > "${DEMO}/DemoBackups/Archive-2026/config/settings.json"
cp "${DEMO}/DemoBackups/Archive-2025/backup-manifest.txt" "${DEMO}/DemoBackups/Archive-2026/backup-manifest.txt"

# Compare pair: small intentional differences
mkdir -p "${DEMO}/CompareLeft/docs" "${DEMO}/CompareRight/docs"
echo "version A" > "${DEMO}/CompareLeft/docs/readme.txt"
echo "version B" > "${DEMO}/CompareRight/docs/readme.txt"
echo "only-left" > "${DEMO}/CompareLeft/docs/left-only.txt"
echo "only-right" > "${DEMO}/CompareRight/docs/right-only.txt"

echo "Demo fixtures ready at:"
echo "  ${DEMO}"
