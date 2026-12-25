import io.calamares.core

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Page {
    id: root
    width: parent ? parent.width : 800
    height: parent ? parent.height : 600

    property string selectedMirror: "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"

    function syncGlobals() {
        var url = customRadio.checked ? customField.text.trim() : root.selectedMirror
        if (!url || url.length === 0) {
            url = "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
        }
        Global.insert("gaokun3_mirror_url", url)
        Global.insert("gaokun3_offline_first", offlineCheck.checked)
        Global.insert("gaokun3_allow_unfree", unfreeCheck.checked)
        Global.insert("gaokun3_migrate_wifi", wifiCheck.checked)
    }

    Component.onCompleted: {
        syncGlobals()
    }

    ScrollView {
        anchors.fill: parent
        clip: true

        ColumnLayout {
            width: root.width - 32
            x: 16
            spacing: Kirigami.Units.smallSpacing

            Label {
                Layout.fillWidth: true
                text: "<h3>NixOS 软件镜像源与安装选项</h3>"
                textFormat: Text.RichText
                wrapMode: Text.WordWrap
            }

            Label {
                Layout.fillWidth: true
                text: "选择安装及系统后续更新使用的 Nix 二进制缓存镜像源（支持更换国内高速源或自定义 URL）。若勾选「优先离线极速安装」，安装器将直接复用本镜像已预编译好的内核、硬件驱动与 KDE 桌面，无需漫长下载。"
                wrapMode: Text.WordWrap
            }

            GroupBox {
                title: "NixOS 软件镜像源（Substituter）"
                Layout.fillWidth: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 4

                    ButtonGroup { id: mirrorGroup }

                    RadioButton {
                        ButtonGroup.group: mirrorGroup
                        checked: true
                        text: "清华大学镜像源 TUNA（推荐） — mirrors.tuna.tsinghua.edu.cn"
                        onCheckedChanged: if (checked) { root.selectedMirror = "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"; root.syncGlobals() }
                    }
                    RadioButton {
                        ButtonGroup.group: mirrorGroup
                        text: "中国科学技术大学 USTC — mirrors.ustc.edu.cn"
                        onCheckedChanged: if (checked) { root.selectedMirror = "https://mirrors.ustc.edu.cn/nix-channels/store"; root.syncGlobals() }
                    }
                    RadioButton {
                        ButtonGroup.group: mirrorGroup
                        text: "南京大学 NJU — mirror.nju.edu.cn"
                        onCheckedChanged: if (checked) { root.selectedMirror = "https://mirror.nju.edu.cn/nix-channels/store"; root.syncGlobals() }
                    }
                    RadioButton {
                        ButtonGroup.group: mirrorGroup
                        text: "上海交通大学 SJTUG — mirror.sjtu.edu.cn"
                        onCheckedChanged: if (checked) { root.selectedMirror = "https://mirror.sjtu.edu.cn/nix-channels/store"; root.syncGlobals() }
                    }
                    RadioButton {
                        ButtonGroup.group: mirrorGroup
                        text: "北京外国语大学 BFSU — mirrors.bfsu.edu.cn"
                        onCheckedChanged: if (checked) { root.selectedMirror = "https://mirrors.bfsu.edu.cn/nix-channels/store"; root.syncGlobals() }
                    }
                    RadioButton {
                        ButtonGroup.group: mirrorGroup
                        text: "NixOS 官方默认源 — cache.nixos.org"
                        onCheckedChanged: if (checked) { root.selectedMirror = "https://cache.nixos.org"; root.syncGlobals() }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        RadioButton {
                            id: customRadio
                            ButtonGroup.group: mirrorGroup
                            text: "自定义镜像源："
                            onCheckedChanged: root.syncGlobals()
                        }
                        TextField {
                            id: customField
                            Layout.fillWidth: true
                            enabled: customRadio.checked
                            placeholderText: "https://your-mirror.example.com/nix-channels/store"
                            onTextChanged: root.syncGlobals()
                        }
                    }
                }
            }

            GroupBox {
                title: "安装策略"
                Layout.fillWidth: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 4

                    CheckBox {
                        id: offlineCheck
                        checked: true
                        text: "优先离线极速安装（零下载复用本镜像内核与 KDE 闭包，缺包时自动回退所选镜像源）"
                        onCheckedChanged: root.syncGlobals()
                    }
                    CheckBox {
                        id: unfreeCheck
                        checked: true
                        text: "允许非自由软件包（allowUnfree，推荐保持勾选以确保高通固件正常）"
                        onCheckedChanged: root.syncGlobals()
                    }
                    CheckBox {
                        id: wifiCheck
                        checked: true
                        text: "将当前已连接的 Wi-Fi 配置一并迁移到新系统"
                        onCheckedChanged: root.syncGlobals()
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                text: "<b>多系统提示：</b>如果内置 NVMe 已有 Windows / Android，请在下一步分区页选择「手动分区」：把现有 EFI 分区（如 nvme0n1p1）设为挂载点 <b>/boot</b> 且<b>不要格式化</b>，将空闲空间新建为 ext4 分区并挂载为 <b>/</b>。安装器会自动备份原有 Visor 引导配置并添加 NixOS 启动项。"
                textFormat: Text.RichText
                wrapMode: Text.WordWrap
            }
        }
    }
}
