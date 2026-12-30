# Запуск программы на отдельной оконной станции Windows: не берёт фокус, мышь и не видна
import ctypes as C, sys, subprocess, msvcrt
from ctypes import wintypes as W
u=C.WinDLL('user32',use_last_error=True); k=C.WinDLL('kernel32',use_last_error=True)
u.CreateDesktopW.restype=W.HANDLE; u.CreateDesktopW.argtypes=[W.LPCWSTR,W.LPCWSTR,C.c_void_p,W.DWORD,W.DWORD,C.c_void_p]
class SI(C.Structure): _fields_=[('cb',W.DWORD),('r',W.LPWSTR),('desk',W.LPWSTR),('title',W.LPWSTR),('x',W.DWORD),('y',W.DWORD),('xs',W.DWORD),('ys',W.DWORD),('xc',W.DWORD),('yc',W.DWORD),('fa',W.DWORD),('fl',W.DWORD),('sw',W.WORD),('cb2',W.WORD),('r2',C.c_void_p),('i',W.HANDLE),('o',W.HANDLE),('e',W.HANDLE)]
class PI(C.Structure): _fields_=[('p',W.HANDLE),('t',W.HANDLE),('pid',W.DWORD),('tid',W.DWORD)]
k.WaitForSingleObject.argtypes=[W.HANDLE,W.DWORD]; k.TerminateProcess.argtypes=[W.HANDLE,W.UINT]; k.GetExitCodeProcess.argtypes=[W.HANDLE,C.POINTER(W.DWORD)]
k.SetHandleInformation.argtypes=[W.HANDLE,W.DWORD,W.DWORD]
timeout,log,cmd=float(sys.argv[1]),sys.argv[2],sys.argv[3:]
# Своя оконная станция: захват курсора (ClipCursor) общий для всей станции пользователя
u.CreateWindowStationW.restype=W.HANDLE; u.CreateWindowStationW.argtypes=[W.LPCWSTR,W.DWORD,W.DWORD,C.c_void_p]
u.GetProcessWindowStation.restype=W.HANDLE; u.SetProcessWindowStation.argtypes=[W.HANDLE]
u.GetUserObjectInformationW.argtypes=[W.HANDLE,C.c_int,C.c_void_p,W.DWORD,C.c_void_p]
ws=u.CreateWindowStationW(None,0,0x10000000,None)
if not ws: sys.exit('no station %d'%C.get_last_error())
name=C.create_unicode_buffer(256); u.GetUserObjectInformationW(ws,2,name,512,None)
old=u.GetProcessWindowStation(); u.SetProcessWindowStation(ws)
desk=u.CreateDesktopW('tests',None,None,0,0x10000000,None); u.SetProcessWindowStation(old)
if not desk: sys.exit('no desktop %d'%C.get_last_error())
f=open(log,'wb'); h=msvcrt.get_osfhandle(f.fileno()); k.SetHandleInformation(h,1,1)
s=SI(); s.cb=C.sizeof(SI); s.desk=name.value+'\\tests'; s.fl=0x100; s.o=s.e=h; p=PI()
if not k.CreateProcessW(None,C.create_unicode_buffer(subprocess.list2cmdline(cmd)),None,None,True,0x08000000,None,None,C.byref(s),C.byref(p)): sys.exit('no process %d'%C.get_last_error())
code=W.DWORD(124)
import time
end=time.time()+timeout; bad=0
while (alive:=k.WaitForSingleObject(p.p,500)) and time.time()<end:
    # Ошибка в самом тестовом скрипте: он уже не завершится сам, ждать до таймаута незачем
    t=open(log,encoding='utf-8',errors='replace').read()
    if 'play/' in t and any('SCRIPT ERROR' in x and '/play/' in y for x,y in zip(t.splitlines(),t.splitlines()[1:])): bad+=1
    if bad>4: break
if alive: k.TerminateProcess(p.p,1)
else: k.GetExitCodeProcess(p.p,C.byref(code))
print('exit',code.value)
