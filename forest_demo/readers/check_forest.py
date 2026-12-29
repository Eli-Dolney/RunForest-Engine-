"""check_forest.py FOREST_FOLDER FAR.json ASKED.json : reads the saved forest without Godot and counts the trees in view again. Also an example of how to read the files."""
import numpy as np,json,sys
f,far,ask=sys.argv[1:4]; F=json.load(open(f+"/forest.json"))
T=np.fromfile(f+"/trees.bin",dtype=[("x","<u2"),("z","<u2"),("y","<u2"),("kind","u1"),("turn","u1"),("size","u1"),("random","u1"),("order","<u2")]); assert len(T)==F["total"]
tile=np.repeat(np.arange(len(F["first"])),np.array(F["count"],int)); n=int(F["tiles_per_side"]); s=F["tile_size"]
x=tile%n*s-F["world_size"]/2+T["x"]/65535*s; z=tile//n*s-F["world_size"]/2+T["z"]/65535*s; y=F["y_min"]+T["y"]*F["y_step"]; size=F["size_min"]+T["size"]*F["size_step"]
d=np.diff(T["order"].astype(int)); assert (d[np.diff(tile)==0]>=0).all(),"not sorted"
H=np.array([[k["height"],k["radius"]] for k in json.load(open(far))])[T["kind"]]; bad=0
print("trees",len(T),"kinds",np.bincount(T["kind"]))
for a in json.load(open(ask)):
    q=a["density"]; o=T["order"]/65535; k=o<=q; g=1 if q>.995 else np.clip((q-o[k])/q/.12,0,1); g=g*g*(3-2*g); sz=size[k]*(.35+.65*g); h=H[k,0]*sz; r=np.hypot(h/2,H[k,1]*sz); see=np.ones(k.sum(),bool)
    for p in a["planes"]: see&=x[k]*p[0]+(y[k]+h/2)*p[1]+z[k]*p[2]-p[3]<=r
    e=abs(int(see.sum())-a["pictures"]); bad+=e>max(3,.0002*see.sum()); print("density",q,"standing",k.sum(),"(panel says",a["standing"],") in view: from the files",see.sum(),"graphics card",a["pictures"])
print("OK" if not bad else "WRONG"); sys.exit(int(bad>0))
