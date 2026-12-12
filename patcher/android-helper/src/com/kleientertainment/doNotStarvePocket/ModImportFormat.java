package com.kleientertainment.doNotStarvePocket;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.File;
import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/** In-memory, bounded transport conversion. Lua owns schema validation and commit. */
public final class ModImportFormat {
    public static final int MAX_INPUT = 8388608;
    public static final int MAX_JSON = 1048576;
    public static final int MAX_TOKEN = 2097152;
    public static final int MAX_EXPANDED = 33554432;
    private ModImportFormat() {}

    public static String prepare(byte[] bytes, String displayName) throws IOException {
        return prepare(bytes, displayName, null);
    }

    /** filesDir is the application private files directory; null preserves Lua-only ZIPs. */
    public static String prepare(byte[] bytes, String displayName, File filesDir) throws IOException {
        if (bytes == null || bytes.length > MAX_INPUT) throw bad("File exceeds 8 MiB");
        String name = displayName == null ? "" : displayName;
        String lower = name.toLowerCase(Locale.ROOT);
        if (lower.endsWith(".zip")) return token(zip(bytes, name.substring(0,name.length()-4), filesDir));
        String text = trim(decode(bytes));
        if (lower.endsWith(".dsmod")) {
            if (text.length() > MAX_TOKEN || !text.startsWith("DSMOD1_")) throw bad("Invalid DSMOD1 token");
            String payload = text.substring(7);
            if (payload.length()==0 || payload.length()%4==1 || !payload.matches("[A-Za-z0-9_-]+")) throw bad("Invalid DSMOD1 encoding");
            if (payload.length()*3L/4 > MAX_JSON) throw bad("Bundle exceeds 1 MiB");
            ModImportAssets.rejectAssetKeys(ModImportAssets.decodeToken(payload));
            // The Lua decoder performs full JSON and canonical transport validation.
            return text;
        }
        if (!lower.endsWith(".json")) throw bad("Choose .dsmod, .json or .zip");
        ModImportAssets.rejectAssetKeys(text);
        return token(text);
    }

    private static String trim(String s) {
        if (s.length()>0 && s.charAt(0)=='\ufeff') s=s.substring(1);
        int a=0,b=s.length();
        while(a<b && space(s.charAt(a))) a++;
        while(b>a && space(s.charAt(b-1))) b--;
        return s.substring(a,b);
    }
    private static boolean space(char c) { return c==' ' || c=='\r' || c=='\n' || c=='\t'; }
    static String decode(byte[] bytes) throws IOException {
        try {
            String s=StandardCharsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString();
            int start=s.startsWith("\ufeff")?1:0;
            if(s.indexOf('\0')>=0 || (s.length()>start && s.charAt(start)==27)) throw bad("Binary content is not supported");
            return s;
        } catch(CharacterCodingException e) { throw bad("File is not valid UTF-8"); }
    }
    private static String token(String json) throws IOException {
        byte[] bytes=json.getBytes(StandardCharsets.UTF_8);
        if(bytes.length==0 || bytes.length>MAX_JSON) throw bad("Bundle exceeds 1 MiB or is empty");
        final char[] alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".toCharArray();
        StringBuilder out=new StringBuilder(7+(bytes.length*4+2)/3).append("DSMOD1_");
        for(int i=0;i<bytes.length;i+=3) {
            int a=bytes[i]&255,b=i+1<bytes.length?bytes[i+1]&255:0,c=i+2<bytes.length?bytes[i+2]&255:0;
            out.append(alphabet[a>>>2]).append(alphabet[((a&3)<<4)|(b>>>4)]);
            if(i+1<bytes.length) out.append(alphabet[((b&15)<<2)|(c>>>6)]);
            if(i+2<bytes.length) out.append(alphabet[c&63]);
        }
        if(out.length()>MAX_TOKEN) throw bad("Token is too large");
        return out.toString();
    }
    private static String zip(byte[] bytes,String archiveName,File filesDir) throws IOException {
        // A complete end-of-central-directory record is required even for streaming ZIP reads.
        int end=-1;
        for(int i=Math.max(0,bytes.length-65557);i+22<=bytes.length;i++) {
            if(bytes[i]==0x50 && bytes[i+1]==0x4b && bytes[i+2]==5 && bytes[i+3]==6) {
                int comment=(bytes[i+20]&255)|((bytes[i+21]&255)<<8);
                if(i+22+comment==bytes.length) end=i;
            }
        }
        if(end<0) throw bad("Incomplete ZIP");
        Map<String,long[]> directory=directory(bytes,end);
        long deadline=System.nanoTime()+5000000000L;
        int total=0,count=0;
        Set<String> seen=new HashSet<String>();
        Map<String,String> sources=new LinkedHashMap<String,String>();
        Map<String,byte[]> assets=new LinkedHashMap<String,byte[]>();
        long nestedExpanded=0;
        byte[] chunk=new byte[4096];
        try(ZipInputStream zin=new ZipInputStream(new ByteArrayInputStream(bytes))) {
            ZipEntry e;
            while((e=zin.getNextEntry())!=null) {
                if(++count>2048 || System.nanoTime()>deadline) throw bad("ZIP exceeds entry or time limit");
                String path=e.getName(); checkPath(path,e.isDirectory());
                long[] central=directory.get(path);
                if(central==null) throw bad("ZIP directory mismatch");
                if(!seen.add(path.toLowerCase(Locale.ROOT))) throw bad("Duplicate ZIP path");
                if(e.getSize()>MAX_EXPANDED || e.getCompressedSize()>MAX_INPUT) throw bad("ZIP entry is too large");
                boolean lua=!e.isDirectory() && path.toLowerCase(Locale.ROOT).endsWith(".lua");
                boolean asset=filesDir!=null && !e.isDirectory() && ModImportAssets.allowed(path);
                if(!e.isDirectory() && !lua && !asset && !documentation(path)) throw bad("Unsupported ZIP asset");
                ByteArrayOutputStream out=new ByteArrayOutputStream();
                int read;
                while((read=zin.read(chunk))!=-1) {
                    if(read>MAX_EXPANDED-total || System.nanoTime()>deadline) throw bad("ZIP exceeds expanded size or time limit");
                    total+=read;
                    if(lua || asset) {
                        if(lua && read>MAX_JSON-out.size()) throw bad("Lua file exceeds 1 MiB");
                        out.write(chunk,0,read);
                    }
                }
                zin.closeEntry(); // Also verifies CRC for ignored documentation.
                if(e.getCrc()!=central[0] || e.getSize()!=central[1] || e.getCompressedSize()!=central[2]) throw bad("ZIP CRC or size mismatch");
                if(asset) {
                    byte[] data=out.toByteArray();
                    nestedExpanded+=ModImportAssets.validate(path,data);
                    if(total+nestedExpanded>MAX_EXPANDED) throw bad("ZIP expanded limit including animations");
                    assets.put(path,data);
                }
                if(lua) {
                    if(path.toLowerCase(Locale.ROOT).endsWith("modworldgenmain.lua")) throw bad("World generation is unsupported");
                    sources.put(path,decode(out.toByteArray()));
                }
            }
        }
        if(count!=directory.size()) throw bad("ZIP entry count mismatch");
        if(total+nestedExpanded>MAX_EXPANDED) throw bad("ZIP expanded limit including animations");
        List<String> roots=new ArrayList<String>();
        for(String path:sources.keySet()) {
            if(path.equals("modmain.lua") || path.endsWith("/modmain.lua")) roots.add(path.substring(0,path.length()-11));
        }
        if(roots.isEmpty() || roots.size()>32) throw bad("ZIP must contain 1 to 32 runtime mods");
        Map<String,Map<String,String>> mods=new LinkedHashMap<String,Map<String,String>>();
        Set<String> names=new HashSet<String>();
        for(String root:roots) {
            if(!sources.containsKey(root+"modinfo.lua")) throw bad("Runtime modinfo.lua is missing");
            String name=root.isEmpty()?archiveName:root.substring(0,root.length()-1);
            if(name.indexOf('/')>=0) name=name.substring(name.lastIndexOf('/')+1);
            if(!name.matches("[A-Za-z0-9_-]{1,64}") || !names.add(name.toLowerCase(Locale.ROOT))) throw bad("Invalid or duplicate mod name");
            mods.put(root,new LinkedHashMap<String,String>());
        }
        for(Map.Entry<String,String> source:sources.entrySet()) {
            String chosen=null;
            for(String root:roots) if(source.getKey().startsWith(root) && (chosen==null || root.length()>chosen.length())) chosen=root;
            if(chosen==null) throw bad("Lua source outside a runtime mod");
            Map<String,String> files=mods.get(chosen);
            if(files.size()>=256) throw bad("Mod exceeds 256 Lua files");
            String relative=source.getKey().substring(chosen.length());
            if(relative.length()>200 || !relative.matches("[A-Za-z0-9_./-]+[.]lua")) throw bad("Unsupported Lua path");
            files.put(relative,source.getValue());
        }
        Map<String,Map<String,byte[]>> modAssets=new LinkedHashMap<String,Map<String,byte[]>>();
        for(String root:roots) modAssets.put(root,new LinkedHashMap<String,byte[]>());
        for(Map.Entry<String,byte[]> asset:assets.entrySet()) {
            String chosen=null;
            for(String root:roots) if(asset.getKey().startsWith(root) && (chosen==null || root.length()>chosen.length())) chosen=root;
            if(chosen==null) throw bad("Asset outside runtime mod");
            String relative=asset.getKey().substring(chosen.length());
            if(relative.toLowerCase(Locale.ROOT).endsWith(".zip") && !relative.toLowerCase(Locale.ROOT).startsWith("anim/")) throw bad("Animation ZIP must be in mod anim directory");
            if(relative.length()>200 || !relative.matches("[A-Za-z0-9_./-]+")) throw bad("Unsupported asset path");
            Map<String,byte[]> own=modAssets.get(chosen);
            if(own.size()+mods.get(chosen).size()>=256) throw bad("Mod exceeds 256 files");
            own.put(relative,asset.getValue());
        }
        String version=assets.isEmpty()?null:ModImportAssets.version(bytes);
        File versionDir=version==null?null:ModImportAssets.destination(filesDir,version);
        StringBuilder json=new StringBuilder("{\"format\":1,\"mods\":[");
        int modIndex=0;
        for(Map.Entry<String,Map<String,String>> mod:mods.entrySet()) {
            if(modIndex++>0) json.append(',');
            String root=mod.getKey();
            String name=root.isEmpty()?archiveName:root.substring(0,root.length()-1);
            name=name.substring(name.lastIndexOf('/')+1);
            json.append("{\"name\":"); quote(json,name); json.append(",\"files\":{");
            int fileIndex=0;
            for(Map.Entry<String,String> file:mod.getValue().entrySet()) {
                if(fileIndex++>0) json.append(','); quote(json,file.getKey()); json.append(':'); quote(json,file.getValue());
                if(json.length()>MAX_JSON) throw bad("Bundle exceeds 1 MiB");
            }
            json.append('}');
            if(versionDir!=null && !modAssets.get(root).isEmpty()) {
                json.append(",\"asset_root\":"); quote(json,new File(versionDir,name).getCanonicalPath());
                json.append(",\"asset_files\":["); int ai=0;
                for(String path:modAssets.get(root).keySet()) {if(ai++>0)json.append(',');quote(json,path);}
                json.append(']');
            }
            json.append('}');
        }
        String result=json.append("]}").toString();
        token(result); // Validate transport size before publishing any asset directory.
        if(versionDir!=null) {
            Map<String,Map<String,byte[]>> publish=new LinkedHashMap<String,Map<String,byte[]>>();
            for(String root:roots) {String n=root.isEmpty()?archiveName:root.substring(0,root.length()-1);n=n.substring(n.lastIndexOf('/')+1);publish.put(n,modAssets.get(root));}
            ModImportAssets.publish(versionDir,publish);
        }
        return result;
    }
    static void checkPath(String path,boolean directory) throws IOException {
        if(path.length()==0 || path.length()>240 || path.startsWith("/") || path.indexOf('\\')>=0 || path.indexOf(':')>=0) throw bad("Unsafe ZIP path");
        String p=directory && path.endsWith("/")?path.substring(0,path.length()-1):path;
        for(String segment:p.split("/",-1)) if(!segment.matches("[A-Za-z0-9_. -]+") || segment.equals(".") || segment.equals("..")) throw bad("Unsafe ZIP path");
    }
    /** Validate central metadata as well as the local stream CRC; ZIP64/spanning is unsupported. */
    static Map<String,long[]> directory(byte[] bytes,int end) throws IOException {
        int entries=u16(bytes,end+10);
        long size=u32(bytes,end+12),offset=u32(bytes,end+16);
        if(u16(bytes,end+4)!=0 || u16(bytes,end+6)!=0 || entries!=u16(bytes,end+8)
            || entries<1 || entries>2048 || offset+size!=end) throw bad("Unsupported ZIP directory");
        Map<String,long[]> result=new LinkedHashMap<String,long[]>();
        int cursor=(int)offset; long expanded=0;
        for(int i=0;i<entries;i++) {
            if(cursor<0 || cursor+46>end || u32(bytes,cursor)!=0x02014b50L) throw bad("Malformed ZIP directory");
            int nameLength=u16(bytes,cursor+28),extra=u16(bytes,cursor+30),comment=u16(bytes,cursor+32);
            long next=(long)cursor+46+nameLength+extra+comment;
            int flags=u16(bytes,cursor+8),method=u16(bytes,cursor+10);
            if(nameLength<1 || nameLength>240 || next>end || (flags&~0x080e)!=0 || (method!=0 && method!=8)
                || u16(bytes,cursor+34)!=0) throw bad("Unsupported ZIP entry");
            byte[] nameBytes=new byte[nameLength]; System.arraycopy(bytes,cursor+46,nameBytes,0,nameLength);
            String name=decode(nameBytes);
            long crc=u32(bytes,cursor+16),compressed=u32(bytes,cursor+20),uncompressed=u32(bytes,cursor+24),local=u32(bytes,cursor+42);
            expanded+=uncompressed;
            if(expanded>MAX_EXPANDED || compressed>MAX_INPUT || local+30>offset || u32(bytes,(int)local)!=0x04034b50L) throw bad("ZIP size or local header mismatch");
            checkPath(name,name.endsWith("/"));
            int mode=(int)(u32(bytes,cursor+38)>>>16),kind=mode&0170000;
            if((kind!=0 && kind!=0100000 && kind!=0040000) || (mode&0111)!=0 && kind!=0040000) throw bad("ZIP link or executable mode");
            int lp=(int)local,ln=u16(bytes,lp+26),le=u16(bytes,lp+28);
            if(u16(bytes,lp+6)!=flags || u16(bytes,lp+8)!=method || local+30+ln+le+compressed>offset || ln!=nameLength) throw bad("ZIP local metadata mismatch");
            for(int k=0;k<ln;k++) if(bytes[lp+30+k]!=nameBytes[k]) throw bad("ZIP local filename mismatch");
            if((flags&8)==0 && (u32(bytes,lp+14)!=crc || u32(bytes,lp+18)!=compressed || u32(bytes,lp+22)!=uncompressed)) throw bad("ZIP local size or CRC mismatch");
            if(result.put(name,new long[]{crc,uncompressed,compressed})!=null) throw bad("Duplicate ZIP directory entry");
            cursor=(int)next;
        }
        if(cursor!=end) throw bad("ZIP directory length mismatch");
        return result;
    }
    private static int u16(byte[] b,int p) { return (b[p]&255)|((b[p+1]&255)<<8); }
    private static long u32(byte[] b,int p) { return (long)u16(b,p)|((long)u16(b,p+2)<<16); }
    private static boolean documentation(String path) {
        String lower=path.toLowerCase(Locale.ROOT),base=lower.substring(lower.lastIndexOf('/')+1);
        return base.matches("(readme|license|licence|copying|changelog|authors)([.](md|txt|rst))?")
            || ((lower.startsWith("docs/") || lower.contains("/docs/")) && base.matches(".*[.](md|txt|rst)"));
    }
    static void quote(StringBuilder out,String s) {
        out.append('"');
        for(int i=0;i<s.length();i++) {
            char c=s.charAt(i);
            switch(c) {
                case '"':out.append("\\\"");break; case '\\':out.append("\\\\");break;
                case '\n':out.append("\\n");break;case '\r':out.append("\\r");break;case '\t':out.append("\\t");break;
                default:if(c<32) {out.append("\\u00").append("0123456789abcdef".charAt(c>>>4)).append("0123456789abcdef".charAt(c&15));} else out.append(c);
            }
        }
        out.append('"');
    }
    private static IOException bad(String message) { return new IOException(message); }
}
