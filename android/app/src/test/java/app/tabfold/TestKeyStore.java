package app.tabfold;

import java.io.InputStream;
import java.io.OutputStream;
import java.security.Key;
import java.security.KeyStoreSpi;
import java.security.Provider;
import java.security.Security;
import java.security.cert.Certificate;
import java.util.Collections;
import java.util.Date;
import java.util.Enumeration;
import javax.crypto.KeyGenerator;

/** A fresh in-memory key per test. The real Store still encrypts and decrypts its test files. */
public final class TestKeyStore extends KeyStoreSpi {
    private static final String PROVIDER = "TabfoldJvmTest";
    private final Key key;

    private TestKeyStore(Key key) {
        this.key = key;
    }

    static void install() throws Exception {
        Key key = KeyGenerator.getInstance("AES").generateKey();
        class TestProvider extends Provider {
            TestProvider() {
                super(PROVIDER, "1.0", "Temporary JVM test key");
                putService(new Service(this, "KeyStore", "AndroidKeyStore",
                        TestKeyStore.class.getName(), null, null) {
                    @Override public Object newInstance(Object ignored) {
                        return new TestKeyStore(key);
                    }
                });
            }
        }
        if (Security.addProvider(new TestProvider()) == -1) {
            throw new IllegalStateException("Test key provider already active");
        }
    }

    static void uninstall() {
        Security.removeProvider(PROVIDER);
    }

    @Override public Key engineGetKey(String alias, char[] password) { return key; }
    @Override public void engineLoad(InputStream in, char[] password) {}
    @Override public boolean engineIsKeyEntry(String alias) { return true; }
    @Override public boolean engineContainsAlias(String alias) { return true; }
    @Override public boolean engineIsCertificateEntry(String alias) { return false; }
    @Override public Certificate engineGetCertificate(String alias) { return null; }
    @Override public Certificate[] engineGetCertificateChain(String alias) { return null; }
    @Override public String engineGetCertificateAlias(Certificate cert) { return null; }
    @Override public Date engineGetCreationDate(String alias) { return new Date(); }
    @Override public Enumeration<String> engineAliases() { return Collections.emptyEnumeration(); }
    @Override public int engineSize() { return 1; }

    @Override public void engineStore(OutputStream out, char[] password) {
        throw new UnsupportedOperationException();
    }
    @Override public void engineDeleteEntry(String alias) {
        throw new UnsupportedOperationException();
    }
    @Override public void engineSetKeyEntry(String alias, Key key, char[] password, Certificate[] chain) {
        throw new UnsupportedOperationException();
    }
    @Override public void engineSetKeyEntry(String alias, byte[] key, Certificate[] chain) {
        throw new UnsupportedOperationException();
    }
    @Override public void engineSetCertificateEntry(String alias, Certificate cert) {
        throw new UnsupportedOperationException();
    }
}
