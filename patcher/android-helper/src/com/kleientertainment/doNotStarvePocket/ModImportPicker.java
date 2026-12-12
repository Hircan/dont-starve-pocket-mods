package com.kleientertainment.doNotStarvePocket;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.provider.OpenableColumns;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.Timer;
import java.util.TimerTask;

/** SAF adapter. Only the fixed private inbox is written; Lua explicitly applies imports. */
public final class ModImportPicker {
    public static final String INBOX = "mobile_mod_phone_inbox_v1";
    public static final int REQUEST_CODE = 0x4D49;
    public static final String SESSION_EXTRA = "dsmods.phone.session";
    private static final String STATE = "dsmods.phone.picker.v1";
    private static final Object LOCK = new Object();
    private static Pending pending;
    private static final ModImportSessionGate gate=new ModImportSessionGate();
    private static long sequence;
    private static final class Pending {
        final String session;
        final long generation;
        boolean working;
        boolean pickerLaunched;
        final ModImportLifetime lifetime=new ModImportLifetime();
        final ModImportSessionGate.Ticket ticket;
        final CancellationSignal cancellation=new CancellationSignal();
        volatile InputStream input;
        Pending(String s) { session=s; generation=++sequence; ticket=gate.begin(s); }
    }
    private ModImportPicker() {}

    /** Called on the native game thread; reserved URLs are always consumed. */
    public static boolean tryOpen(final Activity activity,String url) {
        boolean cancellation=url!=null && url.regionMatches(true,0,"dsmods://cancel",0,15);
        final String reserved=cancellation?"dsmods://cancel":"dsmods://pick";
        if(url==null || !url.regionMatches(true,0,reserved,0,reserved.length())) return false;
        if(url.length()>reserved.length()) {
            char next=url.charAt(reserved.length());
            if(next!='/' && next!='?' && next!='#') return false;
        }
        final String prefix=reserved+"/";
        if(!url.startsWith(prefix)) return true;
        final String session=url.substring(prefix.length());
        if(!session.matches("[A-Za-z0-9_-]{1,80}")) return true;
        if(cancellation) {
            cancelSession(activity.getApplicationContext(),session);
            return true;
        }
        final Pending request;
        synchronized(LOCK) {
            if(pending!=null) {
                if(pending.session.equals(session)) return true;
                cancelSession(activity.getApplicationContext(),pending.session);
            }
            request=new Pending(session); pending=request;
        }
        activity.runOnUiThread(new Runnable() { public void run() {
            startProxy(activity,request);
        }});
        return true;
    }

    private static void startProxy(Activity activity,Pending request) {
        synchronized(LOCK) { if(pending!=request) return; }
        Context context=activity.getApplicationContext();
        if(activity.isFinishing() || activity.isDestroyed()) {
            finish(context,request,"error",null,"File picker is unavailable"); return;
        }
        try {
            Intent proxy=new Intent(activity,ModImportActivity.class);
            proxy.putExtra(SESSION_EXTRA,request.session);
            activity.startActivity(proxy);
        } catch(RuntimeException e) {
            finish(context,request,"error",null,"File picker is unavailable");
        }
    }

    /** Called only by the private standard-launch-mode proxy on its UI thread. */
    public static boolean launchPicker(Activity activity,String session,boolean recreated) {
        if(session==null || !session.matches("[A-Za-z0-9_-]{1,80}")) return false;
        Pending request;
        synchronized(LOCK) {
            if(pending==null) {
                if(recreated) return false;
                pending=new Pending(session);
            }
            request=pending;
            if(!request.session.equals(session)) return false;
            if(activity instanceof ModImportLifetime.Owner) request.lifetime.attach((ModImportLifetime.Owner)activity);
            if(request.working) return true;
            if(request.pickerLaunched) return true;
            request.pickerLaunched=true;
        }
        try {
            Intent pick=new Intent(Intent.ACTION_OPEN_DOCUMENT);
            pick.addCategory(Intent.CATEGORY_OPENABLE);
            pick.setType("*/*");
            pick.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            activity.startActivityForResult(pick,REQUEST_CODE);
            return true;
        } catch(RuntimeException e) {
            finish(activity.getApplicationContext(),request,"error",null,"No file picker is available");
            return false;
        }
    }

    public static boolean isReading(String session) {
        synchronized(LOCK) { return pending!=null && pending.session.equals(session) && pending.working; }
    }

    /** Back on the current proxy cancels only that proxy's session. */
    public static boolean cancel(Activity activity,String session) {
        final Pending request;
        synchronized(LOCK) {
            request=pending;
            if(request==null || !request.session.equals(session) || !(activity instanceof ModImportLifetime.Owner)
                || !request.lifetime.owns((ModImportLifetime.Owner)activity)) return false;
        }
        finish(activity.getApplicationContext(),request,"cancel",null,null);
        new Thread(new Runnable() { public void run() { cancelRead(request); }},"ModImportCancel").start();
        return true;
    }

    private static void cancelSession(Context context,String session) {
        final Pending request;
        synchronized(LOCK) {
            request=pending;
            if(request==null || !gate.isCurrent(request.ticket,session)) return;
            finish(context,request,"cancel",null,null);
        }
        new Thread(new Runnable() { public void run() { cancelRead(request); }},"ModImportCancel").start();
    }

    private static void cancelRead(Pending request) {
        try { request.cancellation.cancel(); } catch(RuntimeException ignored) {}
        try { if(request.input!=null) request.input.close(); } catch(IOException ignored) {}
    }

    /** Return true only for the dedicated result code, including stale results. */
    public static boolean onActivityResult(Activity activity,int requestCode,int resultCode,Intent data) {
        if(requestCode!=REQUEST_CODE) return false;
        final Pending request;
        synchronized(LOCK) {
            request=pending;
            if(request==null || request.working) return true;
            Intent ownerIntent=activity.getIntent();
            String ownerSession=ownerIntent==null?null:ownerIntent.getStringExtra(SESSION_EXTRA);
            if(!(activity instanceof ModImportLifetime.Owner)
                || !request.lifetime.claimResult((ModImportLifetime.Owner)activity,gate,request.ticket,ownerSession)) return true;
            request.working=true;
        }
        final Context context=activity.getApplicationContext();
        if(resultCode!=Activity.RESULT_OK || data==null || data.getData()==null) {
            finish(context,request,"cancel",null,null); return true;
        }
        final Uri uri=data.getData();
        if(!"content".equals(uri.getScheme())) {
            finish(context,request,"error",null,"Choose a document from the file picker"); return true;
        }
        final Timer timeout=new Timer("ModImportTimeout",true);
        timeout.schedule(new TimerTask() { public void run() {
            synchronized(LOCK) { if(pending!=request) return; }
            finish(context,request,"error",null,"Reading the document timed out. Choose the file again.");
            cancelRead(request);
            timeout.cancel();
        }},15000L);
        Thread worker=new Thread(new Runnable() { public void run() {
            try {
                String name=null;
                try(Cursor cursor=context.getContentResolver().query(uri,new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE},null,null,null,request.cancellation)) {
                    if(cursor!=null && cursor.moveToFirst()) {
                        int ni=cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME),si=cursor.getColumnIndex(OpenableColumns.SIZE);
                        if(si>=0 && !cursor.isNull(si) && cursor.getLong(si)>ModImportFormat.MAX_INPUT) throw new IOException("File exceeds 8 MiB");
                        if(ni>=0) name=cursor.getString(ni);
                    }
                }
                if(name==null || name.length()>255) throw new IOException("Document name is unavailable");
                ByteArrayOutputStream out=new ByteArrayOutputStream();
                long deadline=System.nanoTime()+15000000000L;
                android.content.res.AssetFileDescriptor descriptor=context.getContentResolver().openAssetFileDescriptor(uri,"r",request.cancellation);
                if(descriptor==null) throw new IOException("Document is unavailable");
                try(android.content.res.AssetFileDescriptor document=descriptor;
                    InputStream input=document.createInputStream()) {
                    request.input=input;
                    if(input==null) throw new IOException("Document is unavailable");
                    byte[] chunk=new byte[8192]; int n;
                    while((n=input.read(chunk))!=-1) {
                        if(n>ModImportFormat.MAX_INPUT-out.size() || System.nanoTime()>deadline) throw new IOException("File exceeds size or read time limit");
                        synchronized(LOCK) { if(pending!=request) return; }
                        out.write(chunk,0,n);
                    }
                }
                String prepared;
                try { prepared=ModImportFormat.prepare(out.toByteArray(),name,context.getFilesDir()); }
                catch(IOException invalid) {
                    // Conversion exceptions describe bounded format checks or generated private paths;
                    // provider exceptions, URI, document names and source text are never logged.
                    String reason=invalid.getMessage();
                    if(reason==null) reason="format validation";
                    reason=reason.replaceAll("[\\r\\n\\t]"," ");
                    if(reason.length()>160) reason=reason.substring(0,160);
                    android.util.Log.w("ModImport","Document conversion rejected: "+reason);
                    throw invalid;
                }
                finish(context,request,"ok",prepared,null);
            } catch(Exception e) {
                // Provider names, URIs, exceptions, and source text never enter logs or envelopes.
                finish(context,request,"error",null,"Cannot import this file. Use a UTF-8 .dsmod, .json or resource .zip within the supported limits.");
            } finally { request.input=null; timeout.cancel(); }
        }},"ModImportReader");
        worker.start();
        return true;
    }

    public static void save(Activity activity,Bundle out) {
        if(out==null) return;
        synchronized(LOCK) {
            if(pending==null) return;
            Bundle state=new Bundle(); state.putString("session",pending.session); state.putBoolean("working",pending.working);
            state.putLong("generation",pending.generation);
            state.putBoolean("launched",pending.pickerLaunched);
            out.putBundle(STATE,state);
        }
    }
    public static void restore(Activity activity,Bundle saved) {
        if(saved==null) return;
        Bundle state=saved.getBundle(STATE);
        if(state==null) return;
        String session=state.getString("session");
        if(session==null || !session.matches("[A-Za-z0-9_-]{1,80}")) return;
        Pending restored;
        synchronized(LOCK) {
            // Existing workers retain only application context and survive Activity recreation.
            if(pending!=null) return;
            // A worker may finish between save and restore. Never replace its completed inbox.
            long savedGeneration=state.getLong("generation",0);
            if(savedGeneration<=0 || savedGeneration<=sequence) return;
            sequence=savedGeneration;
            restored=new Pending(session); restored.pickerLaunched=state.getBoolean("launched"); pending=restored;
        }
        if(state.getBoolean("working")) finish(activity.getApplicationContext(),restored,"error",null,"Import was interrupted. Choose the file again.");
    }

    private static void finish(final Context context,final Pending request,final String status,final String token,final String message) {
        synchronized(LOCK) {
            if(pending!=request) return;
            gate.complete(request.ticket,new Runnable() { public void run() {
            request.lifetime.complete(new Runnable() { public void run() {
            File temp=new File(context.getFilesDir(),INBOX+".tmp");
            try {
                StringBuilder envelope=new StringBuilder("{\"session\":"); ModImportFormat.quote(envelope,request.session);
                envelope.append(",\"status\":"); ModImportFormat.quote(envelope,status);
                if(token!=null) { envelope.append(",\"token\":"); ModImportFormat.quote(envelope,token); }
                if(message!=null) { envelope.append(",\"message\":"); ModImportFormat.quote(envelope,message); }
                byte[] bytes=envelope.append('}').toString().getBytes(StandardCharsets.UTF_8);
                if(bytes.length>2098176) throw new IOException("Envelope is too large");
                try(FileOutputStream output=new FileOutputStream(temp,false)) { output.write(bytes); output.getFD().sync(); }
                if(!temp.renameTo(new File(context.getFilesDir(),INBOX))) throw new IOException("Inbox rename failed");
            } catch(IOException | RuntimeException ignored) {
                // A failed write exposes no partial envelope. The UI can retry after its timeout.
            } finally { temp.delete(); if(pending==request) pending=null; }
            }});
            }});
        }
    }
}
