// Dictation pill: a red dot while recording, then a row of dots that swell
// with your voice from the middle outwards. They ripple while transcribing.
// Voxtype sets daemonState, audio and theme, and hides the window when idle.
import QtQuick

Item {
    id: root

    property string daemonState: "idle"
    property var audio: null
    property var theme: null

    readonly property bool recording: daemonState === "recording" || daemonState === "streaming"
    readonly property int count: 9
    readonly property int middle: (count - 1) / 2

    property real target: 0 // loudness now, 0 to 1
    property real level: 0 // the same, smoothed
    property var history: [] // recent levels, newest first
    property var sizes: new Array(count).fill(0) // 0 to 1 per dot
    property real time: 0

    function reset() {
        target = 0;
        level = 0;
        history = [];
        sizes = new Array(count).fill(0);
        time = 0;
    }

    onDaemonStateChanged: if (daemonState === "idle" || daemonState === "") reset()

    Connections {
        target: root.audio
        function onFrameReceived(peak, rms, vad, tsMs) {
            // -45 dB and quieter is silence, -10 dB is full size
            const db = peak > 0 ? 20 * Math.log10(peak) : -120;
            root.target = Math.max(0, Math.min(1, (db + 45) / 35));
        }
        function onDisconnected() {
            root.target = 0;
        }
    }

    FrameAnimation {
        running: root.daemonState !== "idle" && root.daemonState !== ""
        onTriggered: {
            const dt = Math.min(0.05, frameTime);
            root.time += dt;

            // Rise quickly, fall slowly
            const speed = root.target > root.level ? 18 : 7;
            root.level += (root.target - root.level) * (1 - Math.exp(-speed * dt));

            // Outer dots follow the middle one with a short delay
            const h = [{ t: root.time, v: root.level }].concat(root.history);
            while (h.length > 1 && root.time - h[h.length - 1].t > 0.4)
                h.pop();
            root.history = h;

            const next = [];
            for (let i = 0; i < root.count; i++) {
                const away = Math.abs(i - root.middle);
                let want;
                if (root.recording) {
                    const past = h.find(e => root.time - e.t >= away * 0.05) || h[h.length - 1];
                    want = past.v * (1 - 0.13 * away);
                } else {
                    want = 0.25 + 0.25 * Math.sin(root.time * 7 - i * 0.7);
                }
                next.push(root.sizes[i] + (want - root.sizes[i]) * (1 - Math.exp(-20 * dt)));
            }
            root.sizes = next;
        }
    }

    Rectangle {
        id: pill

        readonly property real topMargin: root.theme && root.theme.config && root.theme.config.top_margin !== undefined ? Number(root.theme.config.top_margin) : 0.92

        width: row.width + 32
        height: 32
        radius: height / 2
        x: Math.round((root.width - width) / 2)
        y: Math.round(Math.min(root.height - height - 12, root.height * topMargin))
        color: "#e6101012"
        border.width: 1
        border.color: "#1fffffff"

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 12

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                antialiasing: true
                color: root.recording ? "#ff4d4d" : "#66ffffff"
                Behavior on color {
                    ColorAnimation { duration: 200 }
                }
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: root.count

                    Item {
                        required property int index
                        readonly property real size: root.sizes[index] || 0

                        width: 13
                        height: 14

                        Rectangle {
                            anchors.centerIn: parent
                            // Fixed size and scaled, so it grows smoothly between pixels
                            width: 12
                            height: 12
                            radius: 6
                            antialiasing: true
                            scale: (4 + 7 * parent.size) / 12
                            color: "white"
                            opacity: 0.45 + 0.55 * parent.size
                        }
                    }
                }
            }
        }
    }
}
