package com.kleientertainment.doNotStarvePocket;

/** Session identity boundary shared by result delivery, cancellation and inbox publication. */
final class ModImportSessionGate {
    static final class Ticket {
        final String session;
        boolean claimed;
        Ticket(String s) { session=s; }
    }
    private Ticket current;
    synchronized Ticket begin(String session) { current=new Ticket(session); return current; }
    synchronized boolean isCurrent(Ticket ticket,String session) {
        return ticket!=null && current==ticket && ticket.session.equals(session);
    }
    synchronized boolean claim(Ticket ticket,String session) {
        if(!isCurrent(ticket,session) || ticket.claimed) return false;
        ticket.claimed=true; return true;
    }
    synchronized boolean complete(Ticket ticket,Runnable publication) {
        if(current!=ticket) return false;
        current=null;
        publication.run();
        return true;
    }
}
