# Sync Apple Health with Cadence

Pair once in Cadence. Your iPhone reads the Apple Health measures you allow and sends changes to the Mac. The Mac updates your history and returns the weekly review and [calendar archive](Dashboard.md#calendar-reviews), including any workouts and nutrition already imported. Both dashboards refresh automatically. The iPhone keeps the last verified review available offline.

When the Mac [connects to Workout Bridge](Dashboard.md#connect-workout-bridge), new validated workouts appear in the next successful paired review, including an unchanged HealthKit exchange. Cadence can [export workouts from the Mac](Dashboard.md#export-workouts-from-the-mac) after setup. Workout history stays in the Mac database and the iPhone receives the review summary. The phone never runs a Mac export or receives the raw workout files.

## Pair once

1. Run the [updated Cadence apps](Dashboard.md) on both devices. On Mac, install Python 3.11 or newer if needed. The app looks for `python3` in `/opt/homebrew/bin`, `/usr/local/bin` and `/usr/bin`. It includes the history code and needs no active Terminal window or virtual environment. On iPhone, use a signing team and app identifier with [HealthKit and Background Delivery](https://developer.apple.com/documentation/Xcode/configuring-healthkit-access) enabled.
2. Connect both devices to the same trusted Wi-Fi network. Allow local network access on each and incoming connections on the Mac if prompted. A new history can start with the first sync. If you already have history, consider making a private backup of the [active history folder](History.md#where-reviews-live) with imports stopped.
3. **Mac** — Choose **iPhone sync → Pair iPhone**. Keep the sheet open. The code expires after five minutes. Only show it to your own iPhone. Anyone who pairs can update your history and receive the entire review.
4. **iPhone** — Choose **Sync Apple Health** or the toolbar heart, then **Scan code**. Allow camera access or paste the full text code from the Mac. Tap **Pair and sync automatically** and choose read access for weight, steps, sleep and resting heart rate. Clear any clipboard copy.
5. Check **Last sync** on the phone. On the Mac, optionally enable **Open Cadence when I log in**. Approve the login item in System Settings if prompted. Keep the app in a stable location.

**Already paired in Saturday?** Follow the [upgrade steps](Dashboard.md#upgrading-from-saturday) and check **Last sync** before pairing again. Cadence keeps the same pairing identifiers.

If you only used Terminal transfers, those codes were disposable. Use the in-app code once with the same iPhone installation and Mac database. Your saved progress carries over.

## When updates happen

- Keep Cadence running on an awake Mac on the same local network. The pairing sheet can close. Cadence finds the Mac through Bonjour, including after its network address changes. Quitting the Mac app pauses transfers until it reopens.
- Your iPhone checks when Cadence becomes active, then about every two minutes while active. A failed foreground check retries after about 30 seconds. **Sync now** starts a check immediately.
- Cadence also requests [hourly HealthKit background delivery](https://developer.apple.com/documentation/HealthKit/HKHealthStore/enableBackgroundDelivery%28for%3Afrequency%3AwithCompletion%3A%29) for changes. iOS controls timing. A locked phone can defer access to protected data. Open Cadence on your unlocked phone to catch up after time offline or missed background delivery.
- **Last sync** is the last successful exchange. The review ends on the most recent Saturday, inclusive. Later days appear in the next review. If you opened a file manually, return to **Open synced review** on iPhone or press **⌘R** on Mac to see the current review.
- The initial read starts on the Sunday 26 weeks before the current week in the phone’s time zone. Further reads keep that lower bound and track changes separately for each measure. For older records, other Apple measures, workouts and nutrition, use [file imports](History.md).

The pairing sheet and **Data sources** show the result of the latest successful paired exchange in this session. **Health data updated** includes corrections and deletions. **No changes to Health data** means the Mac received no Health changes during that exchange. The phone may still receive a new workout review. Restoring an offline review brings back its sync time without guessing the result.

[Data sources](Dashboard.md#data-sources) flags a paired sync delayed by at least 48 hours when a previous success is known. The Mac tracks successful exchanges in the current session. The phone can restore its last sync from the offline review. An exchange with no new samples updates the sync time while preserving the record and import dates. Check the panel on the affected device for connection errors or unavailable background updates.

## Disconnect or troubleshoot

Choose **Disconnect iPhone** on Mac or **Disconnect Mac** on iPhone to stop sync. Each deletes its own pairing key. Disconnect on both devices before pairing again. The phone also stops Health observers and removes the saved review. It retains query progress for the same history. Your Mac database and reports remain intact. You can change the login item separately.

- **Waiting for your Mac.** Check that the Mac is awake, Cadence is running, and both devices allow [local network access](https://developer.apple.com/documentation/Technotes/tn3179-understanding-local-network-privacy). Some guest networks block connections between devices. Check the Mac’s **iPhone sync** panel for a runtime or database error. Use **Retry** if the receiver stopped.
- **Interrupted update.** The phone checks the Mac’s last committed revision on the next connection. A lost or invalid response leaves the previous verified review available. If only the Mac shows a pairing after setup was interrupted, disconnect there and pair again.
- **Different history.** One phone installation follows one Mac history. An unfamiliar revision stops sync to avoid combining unrelated histories. Check for the original database and phone installation. After reinstalling or losing sync progress, keep the old history private and use manual imports or start a separate history from the original exports with a fresh phone installation. Do not remove the old database until you have verified the replacement.
- **Large updates.** The phone limits a batch to 200,000 changes and 64 MiB encoded. Use the manual file workflow if the limit is exceeded.

## Data and privacy

Cadence uses a local encrypted connection with a temporary invitation key. After pairing, a separate random key in each device’s local Keychain authenticates subsequent TLS connections. The QR code expires on use or when you close the pairing sheet. Bonjour advertises a random service identifier. Cadence uses no hosted service.

The Mac keeps records, identifiers, sources, timestamps and revisions in its local database under account permissions without application-level encryption. Keep that folder private. The iPhone stores protected query progress and the latest paired review in an app folder excluded from backup. Cadence saves no camera frames, pairing codes or duplicate database of raw samples on the phone. Pins, targets and week markers stay local to each device.

- **Read access.** Cadence requests no HealthKit writes. An empty result can mean no data or restricted access. Check Cadence’s access in Health. Changing access stops future reads of that type. It does not erase previously imported records. See [Apple’s authorization guidance](https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data).
- **Corrections.** The Mac validates the version, parent revision, sample UUIDs, units, finite values and offset timestamps before committing a batch. HealthKit uses pounds, counts, beats per minute and hours asleep. Sleep uses the interval end day and merges overlapping asleep stages. Other samples use the start day. The reader uses the sample’s time zone when available and otherwise the phone’s current zone. The [history guide](History.md) describes XML overlap and source selection.
- **Missing information.** A deletion can suppress a stored UUID or a day previously covered by the live source. A deleted XML-only record without a matching UUID or a previously covered day may remain visible. [HealthKit deletion notices are temporary](https://developer.apple.com/documentation/healthkit/hkdeletedobject). Long gaps between updates can miss changes. Compare evidence against Health if dates look wrong.

## Optional one-time transfer

An unpaired phone can still use the [history environment](History.md) and `python3 -m cadence --receive` on Mac. The earlier `python3 -m saturday --receive` command also works. Install the requirements for Terminal QR codes. The receiver uses macOS OpenSSL and tries the Mac’s `en0` address. For another interface, pass a private address such as `python3 -m cadence --receive 192.168.1.20`.

Scan or paste the Terminal code, check the address and tap **Sync once**. Each transfer uses a fresh certificate fingerprint and secret. The receiver stops after one update or five minutes waiting. Control-C stops it early. The phone keeps this review in memory for the session. Use **⌘R** to refresh the Mac dashboard. This path leaves automatic sync off.

## Verify

The paired test sends a fixed synthetic weekly summary over the test connection without advancing the HealthKit revision. It stops the listener, reads back the cached workout date, best, training counts and step average, then verifies a duplicate best cannot replace that cache. The [iPhone simulator check](Dashboard.md#verification) separately reopens a synthetic receipt after relaunch. Neither check reads a real Health store.

Run `sh tests/check_paired_sync.sh` on Mac for synthetic pairing, reconnects, retry timing, observer completions, recovery, changed and unchanged results, deletion-only updates, workout-only refreshes and disconnect. Run `sh tests/check_health_sync.sh` for the one-time transfer. See [Contributing](../CONTRIBUTING.md) for the Python suite.

On a signed test iPhone with a separate history, check the camera, limited read access, first pairing, a correction, a deletion and an unchanged update. Restart both apps and verify reconnection without a code. Test background delivery on the device, offline viewing, Mac sleep and wake, login launch if enabled and disconnect. Check that totals do not double, unreadable measures stay missing and both reviews agree on dates. Never include codes or personal health records in test results.

### Verify background delivery

1. Keep the paired Mac awake with Cadence running on the same network. Finish a foreground sync on the iPhone and note **Last import** for Apple Health under **Data sources** on the Mac.
2. Return to the iPhone Home Screen. Leave Cadence in the background without force-quitting it. Wait for a new reading of an allowed measure, such as steps, after that first sync has finished.
3. Before reopening Cadence on the phone, confirm that **Last import** advanced on the Mac. Avoid file imports and manual transfers during the check. **Last sync** can advance on an unchanged exchange. A new chart point may also fall after the review Saturday.
4. Record the outcome without values or timestamps. If the change appears only after reopening Cadence, record foreground catch-up and leave background delivery unverified. iOS controls timing and can defer access while locked.
