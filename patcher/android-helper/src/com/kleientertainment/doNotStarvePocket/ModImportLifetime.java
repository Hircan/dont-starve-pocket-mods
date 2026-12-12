package com.kleientertainment.doNotStarvePocket;

import java.lang.ref.WeakReference;

/** Keeps result publication before releasing the Activity that owns its temporary URI grant. */
final class ModImportLifetime {
    interface Owner { void releaseImport(); }
    private WeakReference<Owner> owner=new WeakReference<Owner>(null);
    private boolean completed;
    synchronized void attach(Owner replacement) {
        if(!completed) owner=new WeakReference<Owner>(replacement);
    }
    synchronized boolean owns(Owner expected) { return owner.get()==expected; }
    /** Called while the picker holds its session lock, which also protects owner replacement. */
    boolean claimResult(Owner expected,ModImportSessionGate gate,ModImportSessionGate.Ticket ticket,String session) {
        return expected!=null && owns(expected) && gate.claim(ticket,session);
    }
    synchronized void complete(Runnable publication) {
        if(completed) return;
        completed=true;
        try { publication.run(); }
        finally {
            Owner current=owner.get(); owner.clear();
            if(current!=null) current.releaseImport();
        }
    }
}
