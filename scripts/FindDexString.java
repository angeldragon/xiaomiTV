import java.io.File;
import com.android.tools.smali.dexlib2.DexFileFactory;
import com.android.tools.smali.dexlib2.iface.instruction.ReferenceInstruction;
import com.android.tools.smali.dexlib2.iface.reference.StringReference;

/** Read-only diagnostic: locate firmware methods referencing a log tag or key. */
class FindDexString {
    public static void main(String[] args) throws Exception {
        var container = DexFileFactory.loadDexContainer(new File(args[0]), null);
        for (String entry : container.getDexEntryNames()) {
            for (var clazz : container.getEntry(entry).getDexFile().getClasses()) {
                for (var method : clazz.getMethods()) {
                    var impl = method.getImplementation();
                    if (impl == null) continue;
                    for (var instruction : impl.getInstructions()) {
                        if (instruction instanceof ReferenceInstruction ref &&
                            ref.getReference() instanceof StringReference str &&
                            str.getString().contains(args[1])) {
                            System.out.println(clazz.getType() + " " + method.getName() + " : " + str.getString());
                        }
                    }
                }
            }
        }
    }
}
