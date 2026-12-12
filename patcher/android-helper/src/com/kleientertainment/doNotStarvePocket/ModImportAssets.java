package com.kleientertainment.doNotStarvePocket;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import java.util.zip.*;
import javax.xml.parsers.SAXParserFactory;
import org.xml.sax.*;
import org.xml.sax.helpers.DefaultHandler;

/** Private immutable resource versions. No active bundle or save is written here. */
final class ModImportAssets {
 private ModImportAssets() {}
 static boolean allowed(String path) {
  String p=path.toLowerCase(Locale.ROOT);
  return p.endsWith(".tex") || p.endsWith(".xml") || p.endsWith(".zip") && (p.startsWith("anim/") || p.contains("/anim/"));
 }
 static boolean magic(byte[] b,String s){if(b.length<s.length())return false;for(int i=0;i<s.length();i++)if(b[i]!=(byte)s.charAt(i))return false;return true;}
 static long validate(String path,byte[] bytes)throws IOException {
  String p=path.toLowerCase(Locale.ROOT);
  if(p.endsWith(".tex")) {if(!magic(bytes,"KTEX") || bytes.length<8)throw new IOException("Invalid TEX resource");return 0;}
  if(p.endsWith(".xml")) {xml(bytes);return 0;}
  if(!allowed(path))throw new IOException("Unsupported resource");
  return animation(bytes);
 }
 private static void xml(byte[] bytes)throws IOException {
  final String text=ModImportFormat.decode(bytes);
  if(text.length()>ModImportFormat.MAX_JSON || text.contains("<!") || text.indexOf("<?",text.startsWith("<?xml")?5:0)>=0)throw new IOException("Unsupported atlas XML");
  try {
   SAXParserFactory f=SAXParserFactory.newInstance();f.setNamespaceAware(false);
   // Android SAX implementations differ. Lexical declaration rejection above and
   // the rejecting resolver below remain mandatory even if a feature is unavailable.
   disable(f,"http://xml.org/sax/features/external-general-entities");
   disable(f,"http://xml.org/sax/features/external-parameter-entities");
   final boolean[] atlas={false},texture={false};
   f.newSAXParser().parse(new ByteArrayInputStream(bytes),new DefaultHandler(){
    public InputSource resolveEntity(String publicId,String systemId)throws SAXException{throw new SAXException("External entity");}
    public void startElement(String uri,String local,String q,Attributes a)throws SAXException {
     if(!atlas[0]) {if(!q.equals("Atlas"))throw new SAXException("Expected Atlas");atlas[0]=true;}
     if(!q.equals("Atlas")&&!q.equals("Texture")&&!q.equals("Elements")&&!q.equals("Element"))throw new SAXException("Unsupported XML element");
     if(q.equals("Texture")) {String file=a.getValue("filename");if(file==null || !file.matches("[A-Za-z0-9_./-]+[.]tex"))throw new SAXException("Unsafe texture reference");try{ModImportFormat.checkPath(file,false);}catch(IOException e){throw new SAXException(e);}texture[0]=true;}
    }
   });
   if(!atlas[0]||!texture[0])throw new IOException("Atlas texture missing");
  }catch(IOException e){throw e;}catch(Exception e){throw new IOException("Invalid atlas XML",e);}
 }
 private static void disable(SAXParserFactory factory,String feature) {
  try {factory.setFeature(feature,false);}catch(javax.xml.parsers.ParserConfigurationException ignored){}catch(SAXException ignored){}
 }
 private static long animation(byte[] bytes)throws IOException {
  if(bytes.length>ModImportFormat.MAX_INPUT)throw new IOException("Animation input too large");
  int end=-1;for(int i=Math.max(0,bytes.length-65557);i+22<=bytes.length;i++)if(bytes[i]==80&&bytes[i+1]==75&&bytes[i+2]==5&&bytes[i+3]==6&&i+22+((bytes[i+20]&255)|((bytes[i+21]&255)<<8))==bytes.length)end=i;
  if(end<0)throw new IOException("Incomplete animation ZIP");
  Map<String,long[]> central=ModImportFormat.directory(bytes,end);Set<String> seen=new HashSet<String>();
  long total=0,deadline=System.nanoTime()+5000000000L;int count=0;boolean anim=false,build=false;byte[] buf=new byte[8192];
  try(ZipInputStream z=new ZipInputStream(new ByteArrayInputStream(bytes))){ZipEntry e;while((e=z.getNextEntry())!=null){
   String n=e.getName();ModImportFormat.checkPath(n,e.isDirectory());
   if(e.isDirectory()||++count>256||!seen.add(n.toLowerCase(Locale.ROOT)))throw new IOException("Unsupported animation entry");
   boolean ab=n.equals("anim.bin"),bb=n.equals("build.bin"),tex=n.matches("atlas-[0-9]+[.]tex");
   if(!ab&&!bb&&!tex)throw new IOException("Animation only permits anim.bin, build.bin and atlas-N.tex");
   ByteArrayOutputStream prefix=new ByteArrayOutputStream();int read;
   while((read=z.read(buf))!=-1){total+=read;if(total>ModImportFormat.MAX_EXPANDED||System.nanoTime()>deadline)throw new IOException("Animation expanded limit");if(prefix.size()<8)prefix.write(buf,0,Math.min(read,8-prefix.size()));}
   z.closeEntry();long[] c=central.get(n);if(c==null||e.getCrc()!=c[0]||e.getSize()!=c[1]||e.getCompressedSize()!=c[2])throw new IOException("Animation CRC mismatch");
   if(!magic(prefix.toByteArray(),ab?"ANIM":bb?"BILD":"KTEX"))throw new IOException("Animation binary signature");anim|=ab;build|=bb;
  }}
  if(count!=central.size()||!anim&&!build)throw new IOException("Incomplete animation data");return total;
 }
 static String version(byte[] bytes)throws IOException {try{byte[] hash=MessageDigest.getInstance("SHA-256").digest(bytes);StringBuilder out=new StringBuilder();for(byte b:hash)out.append("0123456789abcdef".charAt((b&255)>>>4)).append("0123456789abcdef".charAt(b&15));return out.toString();}catch(Exception e){throw new IOException(e);}}
 static File destination(File filesDir,String version)throws IOException {
  File base=filesDir.getCanonicalFile(),parent=new File(base,"mobile_mod_assets");
  if(!parent.getCanonicalFile().equals(parent.getAbsoluteFile()))throw new IOException("Asset base is a link");
  return new File(parent,version);
 }
 static synchronized void publish(File destination,Map<String,Map<String,byte[]>> mods)throws IOException {
  File parent=destination.getParentFile();if(!parent.isDirectory()&&!parent.mkdirs())throw new IOException("Cannot create asset base");
  if(destination.exists()){verify(destination,mods);return;}
  File temp=File.createTempFile(".pending-","",parent);if(!temp.delete()||!temp.mkdir())throw new IOException("Cannot stage resources");
  boolean moved=false;
  try{
   for(Map.Entry<String,Map<String,byte[]>> mod:mods.entrySet())for(Map.Entry<String,byte[]> item:mod.getValue().entrySet()){
    File file=new File(new File(temp,mod.getKey()),item.getKey());File dir=file.getParentFile();if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Cannot create resource directory");
    if(!file.getCanonicalPath().startsWith(temp.getCanonicalPath()+File.separator))throw new IOException("Resource escaped staging");
    try(FileOutputStream out=new FileOutputStream(file)){out.write(item.getValue());out.getFD().sync();}
   }
   if(!temp.renameTo(destination))throw new IOException("Cannot publish resources");moved=true;
  }finally{if(!moved)remove(temp);}
 }
 private static void verify(File destination,Map<String,Map<String,byte[]>> mods)throws IOException {
  if(!destination.getCanonicalFile().equals(destination.getAbsoluteFile()))throw new IOException("Asset version is a link");
  Set<String> expected=new HashSet<String>();
  for(Map.Entry<String,Map<String,byte[]>> mod:mods.entrySet())for(Map.Entry<String,byte[]> item:mod.getValue().entrySet()){
   File file=new File(new File(destination,mod.getKey()),item.getKey());
   if(!file.getCanonicalFile().equals(file.getAbsoluteFile())||file.length()!=item.getValue().length)throw new IOException("Existing asset version differs");
   try(InputStream in=new FileInputStream(file)){byte[] buf=new byte[8192];int pos=0,n;while((n=in.read(buf))!=-1){for(int i=0;i<n;i++)if(pos>=item.getValue().length||buf[i]!=item.getValue()[pos++])throw new IOException("Existing asset version differs");}if(pos!=item.getValue().length)throw new IOException("Truncated existing asset");}
   expected.add(file.getAbsolutePath());
  }
  verifyTree(destination,expected);if(!expected.isEmpty())throw new IOException("Existing version missing assets");
 }
 private static void verifyTree(File file,Set<String> expected)throws IOException {
  if(!file.getCanonicalFile().equals(file.getAbsoluteFile()))throw new IOException("Existing resource is a link");
  if(file.isDirectory()){File[] children=file.listFiles();if(children==null)throw new IOException("Unreadable resource directory");for(File c:children)verifyTree(c,expected);}
  else if(!expected.remove(file.getAbsolutePath()))throw new IOException("Unexpected existing asset");
 }
 private static void remove(File file){File[] children=file.listFiles();if(children!=null)for(File c:children)remove(c);file.delete();}
 static String decodeToken(String payload)throws IOException {
  ByteArrayOutputStream out=new ByteArrayOutputStream();int bits=0,value=0;
  String alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
  for(int i=0;i<payload.length();i++){int v=alphabet.indexOf(payload.charAt(i));if(v<0)throw new IOException("Invalid token");value=(value<<6)|v;bits+=6;if(bits>=8){bits-=8;out.write((value>>>bits)&255);}}
  return ModImportFormat.decode(out.toByteArray());
 }
 /** Detect external asset metadata even when JSON keys use unicode escapes. Lua checks the rest. */
 static void rejectAssetKeys(String text)throws IOException {
  for(int i=0;i<text.length();i++)if(text.charAt(i)=='"'){
   StringBuilder key=new StringBuilder();boolean closed=false;
   while(++i<text.length()) {char c=text.charAt(i);if(c=='"'){closed=true;break;}if(c=='\\'){
    if(++i>=text.length())break;c=text.charAt(i);if(c=='u'){if(i+4>=text.length())throw new IOException("Malformed JSON escape");try{c=(char)Integer.parseInt(text.substring(i+1,i+5),16);}catch(NumberFormatException e){throw new IOException("Malformed JSON escape");}i+=4;}
   }key.append(c);}
   if(closed){int after=i+1;while(after<text.length()&&Character.isWhitespace(text.charAt(after)))after++;if(after<text.length()&&text.charAt(after)==':'&&(key.toString().equals("asset_root")||key.toString().equals("asset_files")))throw new IOException("External resource paths are forbidden; import ZIP instead");}
  }
 }
}

