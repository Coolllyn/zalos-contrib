#include "test_system_chat_support.h"
#include <QClipboard>
#include <QMimeData>
#include "core/views/chat_controller_views.h"

class TestSystemChatController : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { systemTestSetup(); }
    void init() { systemTestPerTest(); }
    void cleanupTestCase() { systemTestTeardown(); }

    void testSubmitComposerEmptyInputReturnsFalse() {
        ZaloClient client;
        client.setLoggedInForTesting(true);
        client.setMyUidForTesting(QStringLiteral("u-ctl-me"));
        client.selectConversation(QStringLiteral("u-ctl-a"), QStringLiteral("Fixture Controller A"), QString());
        auto* controller = client.chatController();
        QVERIFY(controller != nullptr);
        QVERIFY(!controller->submitComposer(QString(), {}));
        QVERIFY(!controller->submitComposer(QStringLiteral("   "), {}));
    }

    void testSwitchConversationWithoutAnchorReturnsNoScrollRow() {
        ZaloClient client;
        client.setLoggedInForTesting(true);
        client.setMyUidForTesting(QStringLiteral("u-ctl-me"));
        client.selectConversation(QStringLiteral("u-ctl-b"), QStringLiteral("Fixture Controller B"), QString());
        const QVariantMap result = client.chatController()->switchConversation(QString(), QString());
        QCOMPARE(result.value(QStringLiteral("scrollRow")).toInt(), -1);
        QCOMPARE(result.value(QStringLiteral("stickToBottom")).toBool(), true);
    }

    void testSwitchConversationSavesPreviousDraft() {
        ZaloClient client;
        client.setLoggedInForTesting(true);
        client.setMyUidForTesting(QStringLiteral("u-ctl-me"));
        client.selectConversation(QStringLiteral("u-ctl-b"), QStringLiteral("Fixture Controller B"), QString());
        client.chatController()->switchConversation(QStringLiteral("u-ctl-a"), QStringLiteral("Fixture draft"));
        QCOMPARE(client.draftFor(QStringLiteral("u-ctl-a")), QStringLiteral("Fixture draft"));
    }

    void testWaitingAttachmentsStayWithTheirChat() {
        ZaloClient client;
        const QVariantList rows{QVariantMap{{QStringLiteral("url"), QStringLiteral("file:///synthetic/a.png")}}};
        client.parkDraftAttachments(QStringLiteral("u-ctl-a"), rows);
        QVERIFY(client.takeParkedAttachments(QStringLiteral("u-ctl-a")).isEmpty());
        client.setLoggedInForTesting(true);
        client.setMyUidForTesting(QStringLiteral("u-ctl-me"));
        client.parkDraftAttachments(QStringLiteral("u-ctl-a"), rows);
        QVERIFY(client.takeParkedAttachments(QStringLiteral("u-ctl-b")).isEmpty());
        QCOMPARE(client.takeParkedAttachments(QStringLiteral("u-ctl-a")), rows);
        QVERIFY(client.takeParkedAttachments(QStringLiteral("u-ctl-a")).isEmpty());
        client.parkDraftAttachments(QStringLiteral("u-ctl-a"), rows);
        client.logout(false);
        QVERIFY(client.takeParkedAttachments(QStringLiteral("u-ctl-a")).isEmpty());
    }

    void testPastedTableStaysText() {
        ZaloClient client;
        client.setLoggedInForTesting(true);
        client.setMyUidForTesting(QStringLiteral("u-ctl-me"));
        client.selectConversation(QStringLiteral("u-ctl-b"), QStringLiteral("Fixture Controller B"), QString());
        QSignalSpy ready(&client, &ZaloClient::clipboardAttachmentsReady);
        QImage picture(8, 8, QImage::Format_RGB32);
        picture.fill(Qt::red);
        const auto copy = [&picture](const QString& text) {
            auto* mime = new QMimeData;
            mime->setImageData(picture);
            if (!text.isEmpty()) mime->setText(text);
            QGuiApplication::clipboard()->setMimeData(mime);
        };
        copy(QStringLiteral("A\tB\n1\t2\n"));
        QVERIFY(!client.pasteClipboardToDraft());
        copy(QStringLiteral("42"));
        QVERIFY(!client.pasteClipboardToDraft());
        copy(QString());
        QVERIFY(client.pasteClipboardToDraft());
        QTRY_COMPARE(ready.count(), 1);
        copy(QStringLiteral("https://example.invalid/a.png"));
        QVERIFY(client.pasteClipboardToDraft());
        QTRY_COMPARE(ready.count(), 2);
    }

    void testMenuInfoForUnknownMessageHasNoMenu() {
        ZaloClient client;
        const QVariantMap info = client.chatController()->menuInfoFor(QStringLiteral("u-ctl-missing"));
        QCOMPARE(info.value(QStringLiteral("hasMenu")).toBool(), false);
    }
};

int runChatControllerTests(int argc, char** argv) { return runSuite<TestSystemChatController>(argc, argv); }

#include "test_system_chat_controller.moc"
