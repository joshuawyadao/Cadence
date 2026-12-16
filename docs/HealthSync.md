# Sync Apple Health with Saturday

Use this when your iPhone and Mac are on the same trusted Wi-Fi network. You start each transfer. Saturday reads the measures you allow, updates local Mac history and opens the returned review on your phone. **Keep the pairing code private.** Someone who can use it can change the Mac history and receive the entire review, including nutrition and lifts.

## First setup

1. On Mac, follow the [history guide](History.md) to create and activate a Python 3.11+ virtual environment. Run `python3 -m pip install -r requirements.txt` in it for terminal QR codes. The receiver uses macOS OpenSSL. A first sync can start an empty database. Existing files and older records can be imported separately.
2. Open `Saturday.xcodeproj` in Xcode. For your iPhone, select a signing team and an app identifier provisioned for HealthKit. Keep the iOS HealthKit entitlement and privacy descriptions enabled. Build and run Saturday on your iPhone. The Mac target needs no HealthKit access.
3. Before the first update to an existing history, keep a private local backup of `~/Library/Application Support/Saturday` with imports stopped. Avoid cloud-synced folders and this checkout.

## Update the review

1. In a private Terminal window, activate the environment in the Saturday checkout. Run the following command.

   ```sh
   python3 -m saturday --receive
   ```

   Saturday tries the Mac’s `en0` address. For a different interface, pass its private IPv4 address, for example `python3 -m saturday --receive 192.168.1.20`. Allow local network access if prompted. If Terminal is too small for a QR code, paste the text code or enlarge the window and restart the receiver.
2. On iPhone, tap **Sync Apple Health** or the toolbar heart. Choose **Scan code** and point the camera at your own Mac’s code. You can also paste the entire text code. Clear any clipboard copy afterward. Check the Mac address, then tap **Sync with Mac**.
3. Choose read access for weight, steps, sleep and resting heart rate as desired. Allow local network access. Keep the devices awake and unlocked. The receiver closes after the update or after five minutes waiting for a transfer. Control-C stops the receiver.
4. Check the review dates and sources on iPhone. Open Saturday on Mac or press **⌘R** to load the regenerated summary. The review ends on the latest Saturday, inclusive. More recent days enter the next review. Open a card to see logged dates and gaps.

Start a fresh receiver for each update. The opening date is the Sunday 26 weeks before the start of the first sync week, in the phone’s time zone. Subsequent reads use that same lower bound and a separate HealthKit query anchor for each measure. The 26 weeks limit the **initial** read. Older Apple history and additional measures still use [full exports](History.md). Workout and nutrition imports remain separate. There is no background collection or unattended listener.

## Data and recovery

- **Read access.** Saturday requests no HealthKit writes. An empty result can mean no data or restricted access. Check Saturday’s access in Health. Changing access stops future reads of that type. It does not erase previously imported records. See [Apple’s authorization guidance](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data).
- **Corrections.** The Mac validates the version, parent revision, sample UUIDs, units, finite values and offset timestamps before committing a batch. HealthKit uses pounds, counts, beats per minute and hours asleep. Sleep uses the interval end day and merges overlapping asleep stages. Other samples use the start day. The reader uses the sample’s time zone when available and otherwise the phone’s current zone. The [history guide](History.md) describes XML overlap and source selection.
- **Missing information.** A deletion can suppress a stored UUID or a day previously covered by the live source. A deleted XML-only record without a matching UUID or a previously covered day may remain visible. [HealthKit deletion notices are temporary](https://developer.apple.com/documentation/healthkit/hkdeletedobject). Long gaps between updates can miss changes. Compare evidence against Health if dates look wrong.
- **Interrupted transfer.** Get a fresh code from the same Mac and retry. The next pairing identifies the Mac’s committed revision even if the last response was lost. A failed review check leaves the previous phone review open. If the database committed but writing a report failed, run `python3 -m saturday` after resolving the file error.
- **Different history.** One phone installation follows one Mac history. An unfamiliar revision stops sync to avoid combining unrelated histories. Check for the original database and phone installation. After reinstalling or losing sync progress, keep the old history private and use manual imports or start a separate history from the original exports with a fresh phone installation. Do not remove the old database until you have verified the replacement.
- **Large updates.** The phone limits a batch to 200,000 changes and 64 MiB encoded. Use the manual file workflow if the limit is exceeded.

## Privacy

The receiver binds one private IPv4 address on a temporary port. Each pairing has a fresh TLS certificate and random secret. The phone checks the certificate fingerprint before uploading, refuses redirects and uses an ephemeral network session. The Mac retains the records, identifiers, source names, timestamps and revision history in its local database, protected by account permissions without application-level encryption. Keep that folder private. Saturday uses no hosted service.

The phone keeps protected query anchors and revisions in an app directory excluded from backup. The received summary stays in memory for this session. The app does not save the pairing code, camera frames or a second database of raw samples. Pins, targets and week markers stay local to each device.

## Verify

Run `sh tests/check_health_sync.sh` on Mac for a synthetic encrypted round trip, including a wrong pin, lost response and deletion. See [Contributing](../CONTRIBUTING.md) for the Python suite.

On a signed test iPhone with a separate test history, check limited permissions, an unchanged repeat, a correction, a deletion and a cancelled transfer. Confirm that unreadable measures stay missing, totals do not double, the Mac and phone agree on review dates, and manual file opening still works. Never put pairing codes or real health records in test results.
