pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import "../utilities/cards"

Item {
    id: root

    required property var props
    required property DrawerVisibilities visibilities

    anchors.fill: parent
    anchors.margins: Tokens.padding.medium

    StyledFlickable {
        id: view

        anchors.fill: parent
        flickableDirection: Flickable.VerticalFlick
        contentWidth: width
        contentHeight: contentLayout.implicitHeight

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: view
        }

        ColumnLayout {
            id: contentLayout

            width: parent.width
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                StyledText {
                    text: qsTr("Screen Tools")
                    color: Colours.palette.m3onSurface
                    font: Tokens.font.title.builders.medium.weight(Font.Bold).build()
                }
            }

            SectionHeader {
                title: qsTr("Screen Recording")
            }

            Record {
                props: root.props
                visibilities: root.visibilities
            }
        }
    }
}
