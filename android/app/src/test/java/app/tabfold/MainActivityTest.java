package app.tabfold;

import static org.junit.Assert.*;

import android.app.Dialog;
import android.os.SystemClock;
import android.view.HapticFeedbackConstants;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.EditText;
import android.widget.TextView;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import java.util.function.Predicate;
import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.android.controller.ActivityController;
import org.robolectric.annotation.Config;
import org.robolectric.annotation.ConscryptMode;
import org.robolectric.annotation.GraphicsMode;
import org.robolectric.shadow.api.Shadow;
import org.robolectric.shadows.ShadowDialog;
import org.robolectric.shadows.ShadowLooper;
import org.robolectric.shadows.ShadowView;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 37, qualifiers = "en-rCA-w414dp-h896dp-port-night-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@ConscryptMode(ConscryptMode.Mode.OFF)
public class MainActivityTest {
    private ActivityController<MainActivity> controller;
    private View root;

    @Test public void practiceBillIsTemporary() throws Exception {
        controller.pause().stop().restart().start().resume();
        ShadowLooper.idleMainLooper();
        tap(sheet(), "Try a split");
        tap(sheet(), "Mia");
        assertNotNull(find(sheet(), "$24.00"));
        tap(sheet(), "See the history");
        assertNotNull(find(sheet(), "$21.00"));
        tap(sheet(), "Create a group");
        assertNotNull(first(sheet(), v -> v instanceof EditText field && "Group name".contentEquals(field.getHint())));
        assertTrue(controller.get().getBooks().isEmpty());
    }

    @Before public void launch() throws Exception {
        TestKeyStore.install();
        controller = Robolectric.buildActivity(MainActivity.class).setup();
        root = controller.get().getWindow().getDecorView();
        await("Create a group");
        assertNotNull(find(sheet(), "Try a split"));
        assertNotNull(find(root, "Edensplit"));
        assertNotNull(find(root, "Groups"));
        assertNull(first(root, v -> v instanceof android.widget.ImageView));
        assertNull(find(root, "Explore a sample"));
        tap(sheet(), "Skip");
    }

    @After public void close() {
        try {
            if (controller != null) controller.close();
        } finally {
            TestKeyStore.uninstall();
        }
    }

    private void createGroup(String people) throws Exception {
        tap(root, "Create a group");
        fill("Group name", "Lisbon");
        fill("Your name", "Sam");
        if (!people.isEmpty()) fill("Names separated by commas", people);
        tap(sheet(), "Create group");
        await("Add expense");
    }

    @Test public void singleOwnerCanRecordBillsWithoutSelectingATransfer() throws Exception {
        createGroup("");
        tap(root, "Add expense");
        assertNull(find(sheet(), "Transfer"));
        save("Expense", "Rent", "24.50");
        Group g = reload();
        assertEquals(java.util.List.of("Sam"), g.getPeople());
        assertEquals(Map.of("Sam", 2450L), g.getEntries().get(0).getShares());
        assertEquals(0L, g.getMine());
    }

    @Test public void historyOpensGroupAndSwipingDoesNotSelectTab() throws Exception {
        createGroup("Alex, Mia, Theo");
        tap(root, "Add expense");
        save("Expense", "Apartment", "240.00");
        tap(root, "Back");
        View history = button(root, "History");
        ShadowView shadow = Shadow.extract(history);
        int before = shadow.lastHapticFeedbackPerformed();
        swipeUp(history);
        assertNotNull(find(root, "New group"));
        assertEquals(before, shadow.lastHapticFeedbackPerformed());

        tap(root, "History");
        assertEquals(HapticFeedbackConstants.CLOCK_TICK, shadow.lastHapticFeedbackPerformed());
        tap(root, "Apartment");
        tap(sheet(), "Balances after #1  ⌄");
        assertNotNull(find(sheet(), "$180.00"));
        tap(sheet(), "Close");
        tap(root, "Lisbon");
        tap(root, "Balances");
        tap(root, "View reimbursements");
        assertNotNull(find(sheet(), "Mark as paid"));
        tap(sheet(), "Close");
        tap(root, "Photos");
        assertNotNull(find(root, "Add photo"));
    }

    @Test public void pauseShieldsBothActivityAndOpenSheet() throws Exception {
        createGroup("Alex");
        tap(root, "Add expense");
        View form = sheet();
        int flags = controller.get().getWindow().getAttributes().flags;
        assertTrue((flags & WindowManager.LayoutParams.FLAG_SECURE) != 0);
        controller.pause();
        assertNotNull(find(root, "Edensplit"));
        assertNotNull(find(form, "Edensplit"));
        controller.resume();
        assertNull(find(root, "Edensplit"));
        assertNull(find(form, "Edensplit"));
        assertNotNull(find(form, "Split"));
        tap(form, "Close");
    }

    @Test public void changesAndReimbursementSurviveReopeningStore() throws Exception {
        tap(root, "Create a group");
        fill("Group name", "Test picnic");
        fill("Your name", "Ada");
        fill("Names separated by commas", "Ben, Tom");
        tap(sheet(), "Create group");
        await("Add expense");

        tap(root, "Add expense");
        save("Expense", "Coffee", "10.01");
        tap(root, "Coffee");
        tap(sheet(), "Edit expense");
        save("Correction", "Coffee corrected", "10.03");
        assertNull(find(root, "Coffee"));
        tap(root, "Add expense");
        tap(sheet(), "Income");
        save("Income", "Refund", "1.01");
        tap(root, "Add expense");
        tap(sheet(), "Transfer");
        save("Transfer", "Transfer to Ben", "2.00");

        Group group = reload();
        assertEquals("CAD", group.getCurrency());
        assertEquals(4, group.getEntries().size());
        assertEquals(group.getEntries().get(0).getId(), group.getEntries().get(1).getReplaces());
        assertEquals("Income", group.getEntries().get(2).getKind());
        assertEquals("Transfer", group.getEntries().get(3).getKind());
        assertEquals(902L, group.getTotal());
        assertEquals(Map.of("Ada", 801L, "Ben", -500L, "Tom", -301L), group.getBalances());

        tap(root, "Balances");
        tap(root, "View reimbursements");
        tap(sheet(), "Mark as paid");
        tap(sheet(), "Confirm");
        await("You’re owed $3.01");
        Group settled = reload();
        assertEquals(5, settled.getEntries().size());
        assertEquals(Map.of("Ada", 301L, "Ben", 0L, "Tom", -301L), settled.getBalances());
    }

    private Group reload() {
        Store store = new Store(controller.get());
        assertFalse(store.load());
        return store.getCurrent();
    }

    private void save(String kind, String title, String amount) throws Exception {
        fill(kind.equals("Transfer") ? "Transfer" : "E.g. Drinks", title);
        fill("0.00", amount);
        tap(sheet(), "✓  Save " + kind.toLowerCase(java.util.Locale.ROOT));
        await(title);
    }

    private static View sheet() {
        Dialog dialog = ShadowDialog.getLatestDialog();
        assertTrue(dialog.isShowing());
        assertTrue((dialog.getWindow().getAttributes().flags & WindowManager.LayoutParams.FLAG_SECURE) != 0);
        return dialog.getWindow().getDecorView();
    }

    // Disk operations use the app's own worker. Pump the UI until its callback renders.
    private void await(String label) throws Exception {
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
        while (find(root, label) == null && System.nanoTime() < deadline) {
            Thread.sleep(10);
            idle();
        }
        assertNotNull("Missing " + label, find(root, label));
    }

    private static void idle() {
        ShadowLooper.idleMainLooper(400, TimeUnit.MILLISECONDS);
    }

    private static View first(View view, Predicate<View> matches) {
        if (view.getVisibility() != View.VISIBLE) return null;
        if (matches.test(view)) return view;
        if (view instanceof ViewGroup group) {
            for (int i = 0; i < group.getChildCount(); i++) {
                View found = first(group.getChildAt(i), matches);
                if (found != null) return found;
            }
        }
        return null;
    }

    private static View find(View root, String label) {
        return first(root, v -> label.equals(v.getContentDescription())
                || (v instanceof TextView text && label.contentEquals(text.getText())));
    }

    private static void fill(String hint, String value) {
        EditText field = (EditText) first(sheet(), v ->
                v instanceof EditText input && hint.equals(input.getHint()));
        assertNotNull("Missing field " + hint, field);
        field.setText(value);
    }

    private static View button(View root, String label) {
        View v = find(root, label);
        while (v != null && !v.hasOnClickListeners()) {
            v = v.getParent() instanceof View parent ? parent : null;
        }
        assertNotNull("Missing button " + label, v);
        assertTrue(label + " disabled", v.isEnabled());
        return v;
    }

    private static void tap(View root, String label) {
        assertTrue(button(root, label).performClick());
        idle();
    }

    private static void swipeUp(View v) {
        long t = SystemClock.uptimeMillis();
        int[] actions = {MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE, MotionEvent.ACTION_UP};
        for (int i = 0; i < actions.length; i++) {
            MotionEvent event = MotionEvent.obtain(t, t + i * 25L, actions[i],
                    v.getWidth() / 2f, v.getHeight() * (i == 0 ? .9f : .2f), 0);
            v.dispatchTouchEvent(event);
            event.recycle();
        }
        idle();
    }
}
