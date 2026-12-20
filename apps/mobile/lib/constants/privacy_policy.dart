/// Hosted HTTPS privacy policy URL published via GitHub Pages.
const String kPrivacyPolicyUrl =
    'https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html';

const String kAllFilesDisclosureText =
    'Ordo needs All Files Access to organize folders, detect duplicate, '
    'large, and junk files, and undo changes directly on your device. '
    'All file sorting and cleaning run 100% locally—Ordo never deletes '
    'files without your confirmation.';

const String kCloudAiDisclosureText =
    'Optional Cloud AI sends only file names and extensions (and short plain-text '
    'snippets only if you explicitly enable "Send text snippets to cloud AI") directly '
    'over HTTPS to your chosen AI provider using your personal API key. Ordo '
    'operates no servers, collects no analytics, and never uploads your files.';

const String kPrivacyPolicyBody = '''
Ordo Privacy Summary

1. Local-First All Files Access
Ordo uses All Files Access solely to organize shared folders (such as Downloads and Documents), detect exact SHA-256 duplicate, large, and temporary clutter files, and clean user-selected items locally on your device. Protected system directories (/Android/data, /Android/obb, /Android/sandbox), .nomedia sentinels, and files modified within the last 60 seconds are strictly excluded.

2. Zero Telemetry & Zero Cloud Backups
Ordo contains no ads, analytics SDKs, or tracking beacons. Android auto-backup and device-transfer backups are disabled so rules, history logs, and keys stay strictly on your device.

3. Optional Cloud AI (Bring Your Own Key)
Cloud AI classification is off by default. When enabled:
• Your API key is stored encrypted inside Android KeyStore via flutter_secure_storage and never saved in rules.yaml or logs.
• By default, only filenames, extensions, and file sizes are sent over HTTPS (TLS) directly to your selected provider.
• Plain-text file snippets are sent only if you explicitly turn on "Send text snippets to cloud AI".

4. Reversible Organization & Confirmed Cleaning
• Folder organization never deletes files: duplicate matches are moved to Duplicates/ and any batch can be undone in History.
• Storage Cleaner actions require a read-only preview first and an explicit confirmation dialog before permanently deleting user-selected items (which cannot be undone).
''';
