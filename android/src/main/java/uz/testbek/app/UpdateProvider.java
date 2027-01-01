package uz.testbek.app;
import android.content.*;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.*;
public final class UpdateProvider extends ContentProvider {
 private File apk(){return new File(getContext().getCacheDir(),"testbek-update.apk");}
 private void valid(Uri u){if(!"content".equals(u.getScheme())||!"uz.testbek.app.updates".equals(u.getAuthority())||!"/verified.apk".equals(u.getPath()))throw new SecurityException("Invalid update URI");}
 @Override public boolean onCreate(){return true;}
 @Override public String getType(Uri uri){valid(uri);return "application/vnd.android.package-archive";}
 @Override public ParcelFileDescriptor openFile(Uri uri,String mode)throws FileNotFoundException{valid(uri);if(!"r".equals(mode))throw new SecurityException("Read only");return ParcelFileDescriptor.open(apk(),ParcelFileDescriptor.MODE_READ_ONLY);}
 @Override public Cursor query(Uri uri,String[] projection,String selection,String[] args,String sort){valid(uri);MatrixCursor c=new MatrixCursor(new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE});c.addRow(new Object[]{"Testbek.apk",apk().length()});return c;}
 @Override public Uri insert(Uri u,ContentValues v){throw new UnsupportedOperationException();}
 @Override public int delete(Uri u,String s,String[] args){throw new UnsupportedOperationException();}
 @Override public int update(Uri u,ContentValues v,String s,String[] args){throw new UnsupportedOperationException();}
}
