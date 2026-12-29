import se.krka.kahlua.vm.*; import se.krka.kahlua.j2se.*; import se.krka.kahlua.luaj.compiler.LuaCompiler; import zombie.Lua.LuaManager; import java.io.*; import java.util.*;
public class Host {
  static Random R=new Random(7); static PrintStream out=System.out;
  static void fn(KahluaTable e,String n,JavaFunction f){e.rawset(n,f);}
  public static void main(String[] a) throws Exception {
    KahluaTable env=LuaManager.platform.newEnvironment(); LuaManager.env=env; KahluaThread t=new KahluaThread(LuaManager.platform,env); LuaManager.thread=t; t.debugOwnerThread=Thread.currentThread();
    fn(env,"ZombRandFloat",(f,n)->{double x=(Double)f.get(0),y=(Double)f.get(1); f.push(x+(y-x)*R.nextFloat()); return 1;});
    fn(env,"ZombRand",(f,n)->{ int lo=0,hi; if(n>1){lo=((Double)f.get(0)).intValue();hi=((Double)f.get(1)).intValue();} else hi=((Double)f.get(0)).intValue(); f.push((double)(lo+R.nextInt(hi-lo))); return 1;});
    fn(env,"seed",(f,n)->{R=new Random(((Double)f.get(0)).longValue());return 0;});
    fn(env,"nanos",(f,n)->{f.push((double)System.nanoTime());return 1;});
    com.sun.management.ThreadMXBean bean=(com.sun.management.ThreadMXBean)java.lang.management.ManagementFactory.getThreadMXBean(); long me=Thread.currentThread().threadId();
    fn(env,"allocated",(f,n)->{f.push((double)bean.getThreadAllocatedBytes(me));return 1;});
    fn(env,"uptime",(f,n)->{f.push((double)java.lang.management.ManagementFactory.getRuntimeMXBean().getUptime()/1000);return 1;}); fn(env,"nap",(f,n)->{long w=(long)((Double)f.get(0)*1e6); if(w>0)java.util.concurrent.locks.LockSupport.parkNanos(w); return 0;});
    fn(env,"openOut",(f,n)->{try{if(out!=System.out)out.close(); out=new PrintStream(f.get(0).equals("/dev/null")?OutputStream.nullOutputStream():new BufferedOutputStream(new FileOutputStream((String)f.get(0))));}catch(IOException x){throw new RuntimeException(x);}return 0;});
    fn(env,"emit",(f,n)->{StringBuilder b=new StringBuilder(); for(int i=0;i<n;i++){Object o=f.get(i); if(i>0)b.append(' '); b.append(o instanceof Double d?String.format(Locale.ROOT,"%.4f",d):String.valueOf(o));} out.println(b); return 0;});
    String root=a[0]; Set<String> done=new HashSet<>();
    fn(env,"require",(f,n)->{String m=(String)f.get(0); if(m.startsWith("PZAPI")||!done.add(m))return 0; try{run(t,env,root+"/"+m+".lua");}catch(IOException x){throw new RuntimeException(x);} return 0;});
    for(int i=1;i<a.length;i++) run(t,env,a[i]);
    if(out!=System.out)out.close();
  }
  static void run(KahluaThread t,KahluaTable env,String p) throws IOException {
    LuaClosure c; try(FileInputStream in=new FileInputStream(p)){c=LuaCompiler.loadis(in,p.substring(p.lastIndexOf('/')+1),env);}
    Object[] r=t.pcall(c,new Object[0]); if(r[0]!=Boolean.TRUE){System.out.println("LUA ERROR in "+p); for(Object o:r)System.out.println("  "+o); System.exit(1);}
  }
}
