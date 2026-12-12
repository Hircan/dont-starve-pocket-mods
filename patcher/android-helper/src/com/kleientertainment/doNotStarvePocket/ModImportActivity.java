package com.kleientertainment.doNotStarvePocket;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.widget.TextView;

/** Private standard Activity: the game's singleInstance Activity cannot own a SAF result. */
@SuppressWarnings("deprecation")
public final class ModImportActivity extends Activity implements ModImportLifetime.Owner {
    private String session;
    private TextView status;
    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        ModImportPicker.restore(this,saved);
        Intent intent=getIntent();
        session=intent==null?null:intent.getStringExtra(ModImportPicker.SESSION_EXTRA);
        status=new TextView(this);
        status.setText("모드 파일 선택 중…");
        status.setPadding(32,48,32,32);
        setContentView(status);
        if(!ModImportPicker.launchPicker(this,session,saved!=null)) finish();
        else if(ModImportPicker.isReading(session)) status.setText("모드 파일을 읽는 중…\n뒤로 가기를 누르면 취소합니다.");
    }
    @Override protected void onActivityResult(int requestCode,int resultCode,Intent data) {
        if(ModImportPicker.onActivityResult(this,requestCode,resultCode,data)) {
            // Keep this URI permission owner alive until the bounded reader publishes its result.
            if(ModImportPicker.isReading(session)) status.setText("모드 파일을 읽는 중…\n뒤로 가기를 누르면 취소합니다.");
            else finish();
            return;
        }
        super.onActivityResult(requestCode,resultCode,data);
    }
    @Override public void onBackPressed() {
        if(!ModImportPicker.cancel(this,session)) finish();
    }
    @Override public void releaseImport() {
        runOnUiThread(new Runnable() { public void run() {
            if(!isFinishing()) { finishActivity(ModImportPicker.REQUEST_CODE); finish(); }
        }});
    }
    @Override protected void onSaveInstanceState(Bundle out) {
        ModImportPicker.save(this,out);
        super.onSaveInstanceState(out);
    }
}
