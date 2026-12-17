package com.vibenova.app.ui

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.provider.Settings
import androidx.compose.runtime.DisposableEffect
import androidx.compose.material.icons.rounded.Nfc
import com.vibenova.app.data.NfcShareManager
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.BluetoothAudio
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Devices
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Smartphone
import androidx.compose.material.icons.rounded.Speaker
import androidx.compose.material.icons.rounded.Usb
import androidx.compose.material.icons.rounded.VolumeUp
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.JamRole
import com.vibenova.app.data.VibeJamManager
import com.vibenova.app.player.PlayerManager

private data class AudioRouteItem(
    val name: String,
    val typeLabel: String,
    val icon: ImageVector,
    val isActive: Boolean,
)

/**
 * Spotify Connect–style "Connect to a device" sheet (Requirement 7):
 * - Lists real connected Android output devices (Bluetooth, Wired Headphones, USB DAC, Phone Speaker)
 * - Launches Android's native Media Output / Bluetooth switcher
 * - Integrated "Start a VibeJam" banner (up to 5 users) just like Spotify Connect!
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VibeConnectBottomSheet(
    accent: Color,
    onOpenJam: () -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val jamState by VibeJamManager.state.collectAsStateWithLifecycle()

    val routes = remember {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val devices = am?.getDevices(AudioManager.GET_DEVICES_OUTPUTS).orEmpty()
        val mapped = mutableListOf<AudioRouteItem>()
        var hasExternal = false

        for (d in devices) {
            when (d.type) {
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_BLE_HEADSET,
                AudioDeviceInfo.TYPE_BLE_SPEAKER,
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> {
                    hasExternal = true
                    mapped.add(
                        AudioRouteItem(
                            name = d.productName?.toString()?.takeIf { it.isNotBlank() } ?: "Bluetooth Audio",
                            typeLabel = "Bluetooth · Connected",
                            icon = Icons.Rounded.BluetoothAudio,
                            isActive = true,
                        ),
                    )
                }
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> {
                    hasExternal = true
                    mapped.add(
                        AudioRouteItem(
                            name = "Wired Headphones",
                            typeLabel = "3.5mm Audio · Active",
                            icon = Icons.Rounded.Headphones,
                            isActive = true,
                        ),
                    )
                }
                AudioDeviceInfo.TYPE_USB_HEADSET,
                AudioDeviceInfo.TYPE_USB_DEVICE -> {
                    hasExternal = true
                    mapped.add(
                        AudioRouteItem(
                            name = d.productName?.toString()?.takeIf { it.isNotBlank() } ?: "USB Audio DAC",
                            typeLabel = "USB Audio · Active",
                            icon = Icons.Rounded.Usb,
                            isActive = true,
                        ),
                    )
                }
            }
        }
        mapped.add(
            AudioRouteItem(
                name = Build.MODEL ?: "This phone",
                typeLabel = if (hasExternal) "Phone speaker" else "Playing on this phone",
                icon = Icons.Rounded.Smartphone,
                isActive = !hasExternal,
            ),
        )
        mapped.distinctBy { it.name + it.typeLabel }
    }

    fun openSystemAudioOutputSwitcher() {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        // Show system media volume & output panel on Android 10+
        val panelIntent = Intent("android.settings.panel.action.VOLUME").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val btIntent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val opened = runCatching { context.startActivity(panelIntent); true }.getOrDefault(false)
        if (!opened) {
            runCatching { am?.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI) }
            runCatching { context.startActivity(btIntent) }
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Color(0xF5101014),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 6.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Devices, contentDescription = null, tint = accent, modifier = Modifier.size(24.dp))
                Spacer(Modifier.width(10.dp))
                Text("Connect", color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold)
            }
            Spacer(Modifier.height(14.dp))

            // Active / Connected Devices Card
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(20.dp))
                    .background(Color(0xFF1A1A20))
                    .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(20.dp)),
            ) {
                routes.forEachIndexed { idx, route ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { openSystemAudioOutputSwitcher() }
                            .padding(horizontal = 16.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(
                            route.icon,
                            contentDescription = null,
                            tint = if (route.isActive) accent else Color.White.copy(alpha = 0.78f),
                            modifier = Modifier.size(24.dp),
                        )
                        Spacer(Modifier.width(14.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                route.name,
                                color = if (route.isActive) accent else Color.White,
                                fontSize = 15.5.sp,
                                fontWeight = FontWeight.Bold,
                            )
                            Text(route.typeLabel, color = VibeColors.TextSecondary, fontSize = 12.sp)
                        }
                        if (route.isActive) {
                            Icon(Icons.Rounded.VolumeUp, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp))
                        }
                    }
                    if (idx < routes.lastIndex) {
                        HorizontalDivider(color = Color.White.copy(alpha = 0.07f), modifier = Modifier.padding(start = 54.dp))
                    }
                }
            }

            Spacer(Modifier.height(12.dp))

            OutlinedButton(
                onClick = { openSystemAudioOutputSwitcher() },
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(16.dp),
            ) {
                Icon(Icons.Rounded.Speaker, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text("Switch Bluetooth / Cast Output", color = Color.White, fontWeight = FontWeight.SemiBold)
            }

            Spacer(Modifier.height(14.dp))

            // Integrated Spotify Jam–style Banner (up to 5 users!)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(20.dp))
                    .background(
                        Brush.horizontalGradient(
                            listOf(accent.copy(alpha = 0.28f), Color(0xFF1E1E28)),
                        ),
                    )
                    .border(1.dp, accent.copy(alpha = 0.45f), RoundedCornerShape(20.dp))
                    .clickable {
                        onDismiss()
                        onOpenJam()
                    }
                    .padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier.size(44.dp).clip(CircleShape).background(accent.copy(alpha = 0.22f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Rounded.Groups, contentDescription = null, tint = accent, modifier = Modifier.size(24.dp))
                }
                Spacer(Modifier.width(14.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = if (jamState.isActive) "VibeJam Active (${jamState.participants.size}/${VibeJamManager.MAX_USERS})" else "Start a VibeJam",
                        color = Color.White,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.ExtraBold,
                    )
                    Text(
                        text = if (jamState.isActive) "Code: ${jamState.code} · Tap to manage" else "Listen together with up to 5 friends on Wi-Fi",
                        color = VibeColors.TextSecondary,
                        fontSize = 12.5.sp,
                    )
                }
            }
            Spacer(Modifier.height(14.dp))
        }
    }
}

/**
 * VibeJam Collaborative Session Sheet (Requirement 8: limited to 5 users max!).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VibeJamBottomSheet(
    accent: Color,
    playerManager: PlayerManager,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val jamState by VibeJamManager.state.collectAsStateWithLifecycle()

    var displayName by remember { mutableStateOf(Build.MODEL?.take(18) ?: "Listener") }
    var hostIpInput by remember { mutableStateOf("") }
    var nfcStatus by remember { mutableStateOf<String?>(null) }
    val activity = context as? Activity
    val nfcSupported = remember { NfcShareManager.isNfcAvailable(context) }

    DisposableEffect(Unit) {
        onDispose {
            if (activity != null) NfcShareManager.stopNfcTapSession(activity)
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Color(0xF5101014),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 6.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Rounded.Groups, contentDescription = null, tint = accent, modifier = Modifier.size(26.dp))
                Spacer(Modifier.width(10.dp))
                Column(modifier = Modifier.weight(1f)) {
                    Text("VibeJam", color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.ExtraBold)
                    Text(
                        "Live group session · Max ${VibeJamManager.MAX_USERS} listeners",
                        color = VibeColors.TextSecondary,
                        fontSize = 12.5.sp,
                    )
                }
            }

            jamState.errorMessage?.let { err ->
                Spacer(Modifier.height(10.dp))
                Text(err, color = Color(0xFFFF6B6B), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            }

            Spacer(Modifier.height(14.dp))

            if (!jamState.isActive) {
                OutlinedTextField(
                    value = displayName,
                    onValueChange = { displayName = it },
                    label = { Text("Your name") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(12.dp))
                Button(
                    onClick = {
                        VibeJamManager.clearError()
                        VibeJamManager.startHosting(displayName, playerManager)
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = accent, contentColor = Color.Black),
                    shape = RoundedCornerShape(16.dp),
                    modifier = Modifier.fillMaxWidth().height(50.dp),
                ) {
                    Text("Start a Jam (Host)", fontWeight = FontWeight.ExtraBold, fontSize = 15.sp)
                }

                Spacer(Modifier.height(18.dp))
                HorizontalDivider(color = Color.White.copy(alpha = 0.08f))
                Spacer(Modifier.height(14.dp))

                Text("Join a friend's Jam", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = hostIpInput,
                    onValueChange = { hostIpInput = it },
                    placeholder = { Text("Jam Code (e.g. 9BZJQS) or Host IP") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(10.dp))
                OutlinedButton(
                    onClick = {
                        VibeJamManager.clearError()
                        VibeJamManager.joinJam(hostIpInput, displayName, playerManager)
                    },
                    shape = RoundedCornerShape(16.dp),
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                ) {
                    Text("Join Jam", color = Color.White, fontWeight = FontWeight.Bold)
                }
            } else {
                // Active Jam View (Host or Guest)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(Color(0xFF181820))
                        .border(1.dp, accent.copy(alpha = 0.4f), RoundedCornerShape(20.dp))
                        .padding(16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Code: ${jamState.code}",
                                color = accent,
                                fontSize = 20.sp,
                                fontWeight = FontWeight.ExtraBold,
                            )
                            Text(
                                text = "Host: ${jamState.hostAddress}",
                                color = VibeColors.TextSecondary,
                                fontSize = 12.5.sp,
                            )
                        }
                        IconButton(
                            onClick = {
                                val cb = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                cb?.setPrimaryClip(ClipData.newPlainText("VibeJam", jamState.hostAddress))
                            },
                        ) {
                            Icon(Icons.Rounded.ContentCopy, contentDescription = "Copy host", tint = Color.White)
                        }
                        IconButton(
                            onClick = { ExternalTools.shareText(context, jamState.inviteText, "Invite to VibeJam") },
                        ) {
                            Icon(Icons.Rounded.Share, contentDescription = "Share invite", tint = Color.White)
                        }
                    }
                    if (nfcSupported && activity != null) {
                        Spacer(Modifier.height(10.dp))
                        OutlinedButton(
                            onClick = {
                                val uri = NfcShareManager.buildJamUri(jamState.hostAddress, jamState.code)
                                NfcShareManager.startNfcTapSession(activity, uri) { msg ->
                                    nfcStatus = msg
                                }
                            },
                            shape = RoundedCornerShape(14.dp),
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Icon(Icons.Rounded.Nfc, contentDescription = null, tint = accent, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(8.dp))
                            Text("Tap Phone to Connect via NFC", color = Color.White, fontWeight = FontWeight.Bold)
                        }
                        if (!nfcStatus.isNullOrBlank()) {
                            Spacer(Modifier.height(6.dp))
                            Text(nfcStatus!!, color = accent, fontSize = 12.sp)
                        }
                    }
                    if (!jamState.syncedTrackTitle.isNullOrBlank()) {
                        Spacer(Modifier.height(6.dp))
                        Text("Now synced: ${jamState.syncedTrackTitle}", color = Color.White, fontSize = 13.sp)
                    }
                }

                Spacer(Modifier.height(14.dp))
                Text(
                    "Listeners (${jamState.participants.size}/${VibeJamManager.MAX_USERS})",
                    color = Color.White,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.Bold,
                )
                Spacer(Modifier.height(8.dp))

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(18.dp))
                        .background(Color(0xFF17171C)),
                ) {
                    jamState.participants.forEachIndexed { idx, p ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box(
                                modifier = Modifier.size(34.dp).clip(CircleShape).background(accent.copy(alpha = 0.2f)),
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(Icons.Rounded.Person, contentDescription = null, tint = accent, modifier = Modifier.size(18.dp))
                            }
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(p.name, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 14.5.sp)
                                Text(
                                    if (p.isHost) "Host" else "Guest",
                                    color = if (p.isHost) accent else VibeColors.TextSecondary,
                                    fontSize = 11.5.sp,
                                )
                            }
                            if (jamState.role == JamRole.HOST && !p.isHost) {
                                IconButton(onClick = { VibeJamManager.kickParticipant(p.id) }, modifier = Modifier.size(30.dp)) {
                                    Icon(Icons.Rounded.Close, contentDescription = "Remove", tint = VibeColors.TextMuted, modifier = Modifier.size(18.dp))
                                }
                            }
                        }
                        if (idx < jamState.participants.lastIndex) {
                            HorizontalDivider(color = Color.White.copy(alpha = 0.06f))
                        }
                    }
                }

                Spacer(Modifier.height(14.dp))
                Button(
                    onClick = { VibeJamManager.stopJam() },
                    colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFD93838), contentColor = Color.White),
                    shape = RoundedCornerShape(16.dp),
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                ) {
                    Text(if (jamState.role == JamRole.HOST) "End Jam" else "Leave Jam", fontWeight = FontWeight.Bold)
                }
            }
            Spacer(Modifier.height(14.dp))
        }
    }
}
