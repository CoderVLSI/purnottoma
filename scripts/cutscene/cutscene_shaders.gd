extends RefCounted
## All cutscene shaders as source text (GL Compatibility safe), plus a small cache.

static var _cache: Dictionary = {}

const NOISE := """
float hash21(vec2 p){ p = fract(p*vec2(123.34,456.21)); p += dot(p,p+45.32); return fract(p.x*p.y); }
float vnoise(vec2 p){ vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x), mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x), f.y); }
float fbm(vec2 p){ float a=0.5, s=0.0; for(int i=0;i<4;i++){ s+=a*vnoise(p); p=p*2.03+vec2(17.1,9.2); a*=0.5; } return s; }
"""

## Backdrop dome: gradient, sun disc and rays, stars, clouds.
const SKY := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 top : source_color = vec3(0.1,0.15,0.4);
uniform vec3 mid : source_color = vec3(0.5,0.4,0.5);
uniform vec3 horizon : source_color = vec3(1.0,0.8,0.5);
uniform vec3 below : source_color = vec3(0.4,0.35,0.4);
uniform vec3 sun_color : source_color = vec3(1.0,0.85,0.6);
uniform vec3 cloud_color : source_color = vec3(1.0,0.9,0.85);
uniform vec3 cloud_dark : source_color = vec3(0.4,0.35,0.5);
uniform vec3 sun_dir = vec3(0.0,0.2,-1.0);
uniform float sun_size = 0.03;
uniform float sun_glow = 0.6;
uniform float rays = 0.4;
uniform float stars = 0.0;
uniform float clouds = 0.5;
uniform float cloud_scale = 1.0;
uniform float dark = 0.0;
uniform vec3 away : source_color = vec3(0.0);	// the horizon with the sun at your back
uniform float turned = 0.0;		// how much that differs from the side of the sun
uniform float bite = 0.0;		// how much of the sun has been eaten, 0 to 1
varying vec3 dir;
//NOISE
void vertex(){ dir = VERTEX; }
void fragment(){
	vec3 d = normalize(dir);
	float y = d.y;
	float back = turned*smoothstep(0.55,-0.75,dot(normalize(d.xz+vec2(0.0001)),normalize(sun_dir.xz+vec2(0.0001))));
	vec3 c = mix(mix(horizon,away,back), mix(mid,mix(away,top,0.35),back), smoothstep(0.0,0.22,y));
	c = mix(c, top, smoothstep(0.15,0.75,y));
	c = mix(c, below, smoothstep(0.0,-0.12,y));
	vec3 s = normalize(sun_dir);
	float sd = max(dot(d,s),0.0);
	if(stars > 0.0 && y > -0.05){
		vec2 q = vec2(atan(d.x,-d.z)*46.0, y*62.0);
		vec2 id = floor(q); float h = hash21(id);
		vec2 o = vec2(fract(h*37.0),fract(h*91.0))*0.6+0.2;
		float tw = 0.65+0.35*sin(TIME*(1.0+h*3.0)+h*60.0);
		float st = smoothstep(0.13*fract(h*13.0)+0.03,0.0,length(fract(q)-o))*step(0.62,h)*tw;
		float band = fbm(vec2(d.x*3.0+d.y*2.0, d.z*3.0-d.y))*0.35;
		c += (vec3(0.9,0.93,1.0)*st + mid*band*0.6*smoothstep(0.35,0.0,abs(d.x*0.6+d.y-0.55))) * stars * smoothstep(0.0,0.25,y);
	}
	float cl = 0.0;
	if(clouds > 0.0){
		vec2 p = d.xz/(abs(y)+0.16)*1.3*cloud_scale + vec2(TIME*0.006,0.0);
		float n = fbm(p); float n2 = fbm(p+s.xz*0.25);
		cl = smoothstep(0.62-0.32*clouds, 0.86-0.2*clouds, n)*smoothstep(-0.02,0.1,y);
		vec3 cc = mix(cloud_color, cloud_dark, clamp((n2-n)*3.0+0.45,0.0,1.0));
		cc += sun_color*pow(sd,6.0)*0.35;
		c = mix(c, cc, cl*0.85);
	}
	vec3 u = normalize(cross(s, vec3(0.0,1.0,0.02))); vec3 v = cross(u,s);
	float ang = atan(dot(d,u),dot(d,v));
	float r = vnoise(vec2(ang*5.0+20.0,TIME*0.05))*vnoise(vec2(ang*13.0+40.0,3.0-TIME*0.04));
	c += sun_color*(pow(sd,5.0)*0.35 + pow(sd,40.0)*0.55)*sun_glow*(1.0-cl*0.4);
	c += sun_color*r*pow(sd,3.0)*rays*1.3;
	float disc = smoothstep(cos(sun_size*1.15),cos(sun_size*0.85),dot(d,s));
	if(bite > 0.0){
		vec2 q = vec2(dot(d,u),dot(d,v))/max(sun_size,0.001);
		vec2 from = vec2(0.62,0.78)*(2.1-2.0*bite);
		float ba = atan(q.y-from.y,q.x-from.x);
		float eaten = smoothstep(0.07,-0.07,length(q-from)-(1.02+0.05*abs(sin(ba*7.0))))*step(0.0,dot(d,s));
		float body = smoothstep(1.06,0.98,length(q))*step(0.0,dot(d,s));
		c = mix(c, sun_color*vec3(0.05,0.02,0.03), body*eaten*(1.0-cl*0.6));
		c += sun_color*vec3(1.0,0.45,0.25)*smoothstep(0.09,0.0,abs(length(q)-1.02))*eaten*0.5*(1.0-cl*0.7);
		disc *= 1.0-eaten;
	}
	c = mix(c, sun_color*1.6, disc*(1.0-cl*0.6)*step(0.0001,sun_size));
	ALBEDO = max(c*(1.0-dark),vec3(0.0));
}
"""

const WATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 deep : source_color = vec3(0.1,0.3,0.4);
uniform vec3 sky_low : source_color = vec3(1.0,0.8,0.6);
uniform vec3 sky_high : source_color = vec3(0.3,0.4,0.7);
uniform vec3 sun_color : source_color = vec3(1.0,0.85,0.6);
uniform vec3 foam_color : source_color = vec3(0.9,0.9,0.9);
uniform vec3 sun_dir = vec3(0.0,0.2,-1.0);
uniform float wave = 0.2;
uniform float glitter = 1.0;
uniform float ripple = 1.0;
uniform float foam_z = -9999.0;
varying vec3 wp;
//NOISE
float hgt(vec2 p){
	float t = TIME*0.6;
	return sin(p.x*0.21+t)*0.5+sin(p.y*0.31-t*1.2+p.x*0.1)*0.45+sin((p.x+p.y)*0.13+t*0.7)*0.6;
}
void vertex(){
	wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	VERTEX.y += hgt(wp.xz)*wave;
}
void fragment(){
	vec3 to_cam = CAMERA_POSITION_WORLD-wp; float dist = length(to_cam);
	vec3 V = to_cam/dist;
	vec2 p = wp.xz; float e = 0.35; float t = TIME*0.25;
	float f = 1.0/(1.0+dist*0.018);
	vec2 g = vec2(hgt(p+vec2(e,0.0))-hgt(p), hgt(p+vec2(0.0,e))-hgt(p))/e*wave;
	vec2 q = p*0.55+vec2(t,-t*0.7);
	float n0 = fbm(q); vec2 g2 = vec2(fbm(q+vec2(0.12,0.0))-n0, fbm(q+vec2(0.0,0.12))-n0)*2.4*ripple*f;
	vec3 N = normalize(vec3(-g.x-g2.x,1.0,-g.y-g2.y));
	float fr = 0.12+0.88*pow(1.0-clamp(dot(N,V),0.0,1.0),3.5);
	vec3 R = reflect(-V,N); R.y = abs(R.y);
	vec3 sky = mix(sky_low, sky_high, smoothstep(0.0,0.6,R.y));
	vec3 c = mix(deep*(0.75+0.5*n0), sky, clamp(fr,0.0,1.0));
	vec3 s = normalize(sun_dir); float sd = max(dot(R,s),0.0);
	c += sun_color*(pow(sd,14.0)*0.22+pow(sd,220.0)*1.4)*glitter;
	if(foam_z > -9000.0){
		float k = wp.z-foam_z + sin(wp.x*0.35+TIME*0.5)*0.9 + (fbm(p*0.6)-0.5)*4.0;
		float fo = 0.0;
		for(int i=0;i<3;i++){ float o = k + float(i)*4.2 + sin(TIME*0.45+float(i)*1.7)*1.1; fo += smoothstep(1.2,0.0,abs(o))*(0.9-0.25*float(i)); }
		c = mix(c, foam_color, clamp(fo*(0.35+fbm(p*2.5)),0.0,1.0));
	}
	ALBEDO = c;
}
"""

const CLOUDSEA := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 light : source_color = vec3(1.0,0.95,0.9);
uniform vec3 shade : source_color = vec3(0.6,0.55,0.75);
uniform vec3 sun_color : source_color = vec3(1.0,0.8,0.6);
uniform vec3 sun_dir = vec3(0.0,0.2,-1.0);
uniform float amp = 3.0;
uniform float scale = 0.05;
uniform float speed = 0.02;
uniform float hollow = 0.0;
varying vec3 wp;
//NOISE
float puff(vec2 p){ float n = fbm(p+vec2(TIME*speed,0.0)); return n*n*1.7; }
void vertex(){
	wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	VERTEX.y += puff(wp.xz*scale)*amp - hollow*smoothstep(hollow*6.0,0.0,length(wp.xz));
}
void fragment(){
	vec2 p = wp.xz*scale; float a = puff(p);
	vec2 sxz = normalize(sun_dir.xz+vec2(0.0001));
	float b = puff(p+sxz*0.06);
	float fine = fbm(wp.xz*scale*5.0+vec2(TIME*speed*2.0,0.0));
	float l = clamp(a*0.95+(a-b)*2.6+0.18+(fine-0.5)*0.35,0.0,1.0);
	vec3 V = normalize(wp-CAMERA_POSITION_WORLD);
	float back = pow(max(dot(V,normalize(sun_dir)),0.0),8.0);
	ALBEDO = mix(shade,light,l)+sun_color*back*0.45*(0.4+l);
}
"""

const GROUND := """
shader_type spatial;
render_mode cull_back, specular_disabled;
uniform vec3 col_a : source_color = vec3(0.3,0.4,0.2);
uniform vec3 col_b : source_color = vec3(0.45,0.4,0.25);
uniform vec3 col_c : source_color = vec3(0.35,0.3,0.28);
uniform float cracks = 0.0;
uniform float furrows = 0.0;
uniform float wet_z = 9999.0;
uniform float roads = 0.0;		// so many roads meet in the middle
uniform vec3 road_col : source_color = vec3(0.5,0.45,0.35);
varying vec3 wp; varying vec3 wn;
//NOISE
float cell(vec2 p){ vec2 i=floor(p), f=fract(p); float a=8.0, b=8.0;
	for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++){ vec2 g=vec2(float(x),float(y)); float h=hash21(i+g);
		vec2 o=g+vec2(h,fract(h*57.0))-f; float d=dot(o,o); if(d<a){b=a;a=d;} else if(d<b){b=d;} }
	return sqrt(b)-sqrt(a); }
void vertex(){ wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; wn = NORMAL; }
void fragment(){
	float n = fbm(wp.xz*0.18); float m = fbm(wp.xz*1.7);
	vec3 c = mix(col_a,col_b,smoothstep(0.3,0.62,n));
	c = mix(c,col_c,smoothstep(0.9,0.65,wn.y));
	c *= 0.72+0.56*m;
	if(furrows>0.0) c *= 1.0-furrows*0.45*smoothstep(0.2,0.9,abs(sin(wp.x*1.6+(n-0.5)*0.8)));
	if(cracks>0.0) c *= 1.0-cracks*0.75*smoothstep(0.09,0.0,cell(wp.xz*0.55+vec2(m*0.25)));
	c *= 1.0-0.45*smoothstep(3.0,-1.0,wp.z-wet_z+(n-0.5)*3.0)*step(wet_z,9000.0);
	if(roads>0.0){
		float rr = length(wp.xz); float ra = atan(wp.x,-wp.z);
		float side = abs(sin(ra*roads*0.5))*rr/(roads*0.5)+(n-0.5)*2.2;
		float way = smoothstep(2.6,1.7,side)*(0.75+0.25*m); way = max(way, smoothstep(9.0,7.5,rr+(m-0.5)*2.0));
		c = mix(c, road_col*(0.7+0.5*m), way*0.8);
	}
	ALBEDO = c; ROUGHNESS = 0.95;
}
"""

## Polished circular floor with an inlaid sixteen-petal pattern that can glow.
const FLOOR := """
shader_type spatial;
render_mode cull_back;
uniform vec3 col_a : source_color = vec3(0.8,0.75,0.7);
uniform vec3 col_b : source_color = vec3(0.6,0.55,0.6);
uniform vec3 inlay : source_color = vec3(1.0,0.75,0.35);
uniform float radius = 12.0;
uniform float glow = 0.4;
uniform float fade_edge = 0.0;
uniform float rough = 0.25;
varying vec3 lp;
//NOISE
void vertex(){ lp = VERTEX; }
void fragment(){
	float r = length(lp.xz)/radius; float a = atan(lp.x,lp.z);
	float w = fwidth(r)*1.2+0.0022;
	float ln = 0.0;
	ln += smoothstep(w,0.0,abs(r-0.94)); ln += smoothstep(w,0.0,abs(r-0.9)); ln += smoothstep(w,0.0,abs(r-0.3)); ln += smoothstep(w,0.0,abs(r-0.12));
	float pet = 0.42+0.3*abs(sin(a*8.0)); ln += smoothstep(w*1.6,0.0,abs(r-pet))*step(0.3,r);
	float pet2 = 0.16+0.12*abs(cos(a*4.0)); ln += smoothstep(w*1.6,0.0,abs(r-pet2));
	ln = clamp(ln,0.0,1.0);
	float ti = step(0.5,fract(a*16.0/6.28318))*0.35+step(pet,r)*0.4;
	vec3 c = mix(col_a,col_b,ti)*(0.88+0.24*fbm(lp.xz*0.9));
	ALBEDO = mix(c,inlay,ln); ROUGHNESS = rough; METALLIC = ln*0.6;
	EMISSION = inlay*ln*glow;
	if(fade_edge>0.0){ float k = smoothstep(1.0,1.0-fade_edge,r); ALBEDO*=k; EMISSION*=k; }
}
"""

## Points of light, petals, smoke, rain. Position is a pure function of "t"/"p", so seeking is exact.
const PARTICLES := """
shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, //BLEND;
uniform int mode = 0;
uniform float t = 0.0;
uniform float p = 0.0;
uniform float alpha = 1.0;
uniform vec3 area = vec3(10.0,6.0,10.0);
uniform vec3 color : source_color = vec3(1.0,0.85,0.5);
uniform vec3 color2 : source_color = vec3(1.0,0.6,0.4);
uniform float size = 0.05;
uniform float speed = 0.3;
varying vec4 sd; varying float al;
void vertex(){
	sd = INSTANCE_CUSTOM; vec2 q = VERTEX.xy; vec3 c = vec3(0.0); al = 1.0;
	float s = size*(0.45+1.1*sd.w); vec2 stretch = vec2(1.0);
	float k1 = fract(sd.x*17.0+sd.y*5.0), k2 = fract(sd.z*23.0+sd.w*7.0);
	if(mode==0||mode==1||mode==4){
		float sg = mode==1 ? -1.0 : 1.0;
		float h = fract(sd.y+sg*t*speed*(0.5+k1)/area.y);
		c = vec3((sd.x-0.5)*area.x, h*area.y, (sd.z-0.5)*area.z);
		float w = mode==1 ? 0.55 : 0.3;
		c.x += sin(t*(0.5+k1)+k2*30.0)*w; c.z += cos(t*(0.4+k2)+k1*30.0)*w;
		al = smoothstep(0.0,0.12,h)*smoothstep(1.0,0.75,h);
		if(mode==0) al *= 0.55+0.45*sin(t*(1.0+k1*3.0)+k2*40.0);
		if(mode==1){ float a = t*(0.6+k1*1.5)+k2*40.0; float b = t*(0.9+k2)+k1*20.0;
			q = vec2(q.x*cos(a)-q.y*sin(a)*cos(b)*0.8, q.x*sin(a)+q.y*cos(a)*(0.35+0.65*abs(cos(b)))); }
		if(mode==4){ s *= 0.6+h*1.4; float a = k1*6.28+t*0.15*(k2-0.5); q = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*q; }
	} else if(mode==5){
		float h = fract(sd.y-t*speed*(0.8+0.4*k1)/area.y);
		c = vec3((sd.x-0.5)*area.x, h*area.y, (sd.z-0.5)*area.z); stretch = vec2(0.06,3.0);
	} else {
		float u = sd.x*6.28318; float v = sd.y*2.0-1.0; vec3 d = vec3(cos(u)*sqrt(1.0-v*v), v, sin(u)*sqrt(1.0-v*v));
		if(mode==2){ // gather inwards in a spiral
			float k = clamp(p*1.6-sd.z*0.6,0.0,1.0); float e = 1.0-k*k; float a = k*4.0;
			d = vec3(d.x*cos(a)-d.z*sin(a), d.y*0.75, d.x*sin(a)+d.z*cos(a));
			c = d*area.x*e*(0.45+0.75*k1); al = smoothstep(0.0,0.15,k)*smoothstep(1.0,0.93,k); s *= 0.6+0.8*k;
		} else if(mode==3){ // burst outwards
			float k = clamp(p,0.0,1.0); float e = 1.0-pow(1.0-k,3.0); d.y = d.y*0.7+0.18;
			c = d*area.x*e*(0.25+0.95*k1)+vec3(0.0,k*k*area.y*0.2,0.0); al = smoothstep(1.0,0.35,k)*step(0.001,k); s *= 1.4-0.9*k;
		} else { // 6: rise like released souls
			float k = clamp(p*1.7-sd.z*0.7,0.0,1.0);
			c = vec3((sd.x-0.5)*area.x*(1.0-0.55*k),(sd.y*0.4+k*k*1.2)*area.y,(sd.w-0.5)*area.z*(1.0-0.55*k)); c.x += sin(k*7.0+k1*20.0)*0.45; c.z += cos(k*6.0+k2*20.0)*0.45;
			al = smoothstep(0.0,0.1,k)*smoothstep(1.0,0.6,k);
		}
	}
	vec4 vw = VIEW_MATRIX*MODEL_MATRIX*vec4(c,1.0);
	al *= smoothstep(0.25,1.1,-vw.z);
	VERTEX = vw.xyz+vec3(q*stretch*s,0.0);
	NORMAL = vec3(0.0,0.0,1.0);
}
void fragment(){
	vec2 u = UV*2.0-1.0; float r = length(u); float a;
	if(mode==1){ float w = 0.62*sqrt(max(1.0-u.y*u.y,0.0))*(0.75+0.35*u.y); a = smoothstep(w,w-0.14,abs(u.x)); a *= 0.92; }
	else if(mode==4){ a = pow(max(1.0-r,0.0),1.5)*0.5; }
	else if(mode==5){ a = (1.0-abs(u.x))*(1.0-abs(u.y))*0.35; }
	else { a = pow(max(1.0-r,0.0),2.2)+smoothstep(0.3,0.12,r)*0.9; }
	vec3 c = mix(color,color2,fract(sd.w*9.0+sd.x*3.0));
	if(mode==1) c *= 0.78+0.3*u.y+0.2*fract(sd.z*7.0);
	ALBEDO = c; ALPHA = clamp(a*al*alpha,0.0,1.0);
}
"""

const HALO := """
shader_type spatial;
render_mode unshaded, blend_add, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0,0.8,0.5);
uniform float amount = 1.0;
uniform float ray = 0.6;
uniform float ring = 0.0;
varying float fade;
void vertex(){ vec4 c = VIEW_MATRIX*MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0); float s = length(MODEL_MATRIX[0].xyz);
	fade = smoothstep(0.5,2.5,-c.z);
	VERTEX = c.xyz+vec3(VERTEX.xy*s,0.0); NORMAL = vec3(0.0,0.0,1.0); }
void fragment(){
	vec2 u = UV*2.0-1.0; float r = length(u); float a = atan(u.x,u.y);
	float g = pow(max(1.0-r,0.0),2.6);
	float sp = pow(abs(cos(a*8.0+TIME*0.06)),14.0)*0.6+pow(abs(cos(a*5.0-TIME*0.09)),20.0)*0.4;
	g += sp*ray*smoothstep(1.0,0.15,r)*pow(max(1.0-r,0.0),1.2)*0.6;
	g += ring*smoothstep(0.025,0.0,abs(r-0.55))*0.8;
	ALBEDO = color; ALPHA = clamp(g*amount*fade,0.0,1.0);
}
"""

const SHAFT := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0,0.85,0.6);
uniform float amount = 0.3;
uniform float seed = 0.0;
varying float fade;
//NOISE
void vertex(){ vec4 v = MODELVIEW_MATRIX*vec4(VERTEX,1.0); fade = smoothstep(0.5,4.0,-v.z); }
void fragment(){
	float n = vnoise(vec2(UV.x*7.0+seed,TIME*0.12+seed))*0.7+vnoise(vec2(UV.x*19.0+seed,TIME*0.09))*0.4;
	float e = smoothstep(0.0,0.35,UV.x)*smoothstep(1.0,0.65,UV.x)*smoothstep(1.0,0.35,UV.y)*smoothstep(0.0,0.1,UV.y);
	ALBEDO = color; ALPHA = clamp(n*e*amount*fade,0.0,1.0);
}
"""

## Painted warriors for the far part of a host: horns, shoulders, a spear, now and then a torn banner. Two triangles each.
const HORDE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 color : source_color = vec3(0.1,0.05,0.06);
uniform vec3 edge : source_color = vec3(0.75,0.22,0.1);
uniform vec3 eyes : source_color = vec3(1.0,0.35,0.15);
uniform float light = 0.0;
varying vec4 sd;
void vertex(){
	sd = INSTANCE_CUSTOM;
	vec3 o = (MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz; float s = length(MODEL_MATRIX[0].xyz);
	vec3 f = CAMERA_POSITION_WORLD-o; f.y = 0.0; f = normalize(f); vec3 r = vec3(f.z,0.0,-f.x);
	float b = abs(sin(TIME*(1.6+sd.y)+sd.x*40.0))*0.12;
	vec3 w = o+r*VERTEX.x*s*(sd.z>0.5?1.0:-1.0)+vec3(0.0,(VERTEX.y-0.15+b)*s,0.0);
	VERTEX = (inverse(MODEL_MATRIX)*vec4(w,1.0)).xyz;
}
void fragment(){
	vec2 p = vec2((UV.x-0.5)*2.4,(1.0-UV.y)*5.0);
	float a = 0.0; float x = abs(p.x);
	float w = mix(0.3,0.62,smoothstep(0.0,1.35,p.y))*smoothstep(1.72,1.4,p.y);		// legs and shoulders
	a = max(a, step(x,w)*step(p.y,1.72));
	a *= 1.0-step(p.y,0.6)*step(x,0.07);
	vec2 h = p-vec2(0.0,1.85); a = max(a, step(length(h*vec2(1.0,0.85)),0.25));	// head
	float hy = 1.95+pow(x*1.7,1.4)*(0.55+0.5*sd.y); a = max(a, step(abs(p.y-hy),0.09*(1.0-x*1.3))*step(x,0.62)*step(0.12,x));	// horns
	float sx = p.x-0.82+(p.y-1.5)*(sd.x-0.5)*0.16; float top = 2.7+sd.y*1.0;
	a = max(a, step(abs(sx),0.035)*step(p.y,top));			// spear
	a = max(a, step(abs(sx),0.13*(1.0-(p.y-top)*2.0))*step(top,p.y)*step(p.y,top+0.5));
	float fl = 0.0;
	if(sd.w>0.5){
		float fx = 0.82-p.x; float wave = sin(p.x*3.0+TIME*3.0+sd.x*20.0)*0.1;
		a = max(a, step(abs(sx),0.05)*step(p.y,4.9));
		fl = step(0.0,fx)*step(fx,1.75-0.35*sin(p.y*9.0+sd.x*9.0)-0.2*sin(p.y*23.0))*step(3.3+wave,p.y)*step(p.y,4.75+wave); a = max(a,fl);
	}
	if(a<0.5) discard;
	float up = smoothstep(1.3,2.2,p.y)*(0.25+0.5*sd.y);
	vec3 c = mix(color*(0.7+0.6*sd.y),edge,up*0.45);
	c = mix(c, edge*0.55, fl*0.7);
	float e = smoothstep(0.075,0.03,length(vec2(x-0.1,p.y-1.88)));
	c = mix(c, eyes*2.0, e);
	ALBEDO = mix(c, vec3(1.5,1.25,0.8), light);
}
"""

## A flying light: the colour of each is in its custom data. The first of each is round; the others are pieces of its tail, from here to there
## (first column of the matrix), as wide as the second column says at either end.
const COMET := """
shader_type spatial;
render_mode unshaded, blend_add, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float ring = 0.0;
varying vec4 cl;
varying float tail;
void vertex(){ vec4 c = VIEW_MATRIX*MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0); float s = MODEL_MATRIX[1].x;
	cl = INSTANCE_CUSTOM; cl.a *= smoothstep(0.5,2.5,-c.z); tail = step(0.5,MODEL_MATRIX[1].z);
	if(tail<0.5) VERTEX = c.xyz+vec3(VERTEX.xy*s,0.0);
	else {
		vec3 way = mat3(VIEW_MATRIX)*MODEL_MATRIX[0].xyz; float k = VERTEX.x*0.5+0.5;
		vec3 p = c.xyz+way*k; vec3 side = cross(way,p); side = side/max(length(side),0.0001);
		VERTEX = p+side*VERTEX.y*mix(s,MODEL_MATRIX[1].y,k);
	}
	NORMAL = vec3(0.0,0.0,1.0); }
void fragment(){
	vec2 u = UV*2.0-1.0; if(tail>0.5) u.x = 0.0; float r = length(u);
	float g = pow(max(1.0-r,0.0),2.4)*0.8+smoothstep(0.32,0.1,r);
	if(tail>0.5) g = pow(max(1.0-r,0.0),1.6)*0.75;
	if(ring>0.5) g = smoothstep(0.16,0.0,abs(r-0.72));
	ALBEDO = mix(cl.rgb,vec3(1.0,0.97,0.9),smoothstep(0.3,0.05,r)*0.8*(1.0-ring)); ALPHA = clamp(g*cl.a,0.0,1.0);
}
"""

## A torn hole in the sky, dark inside, the edge still glowing.
const RIFT := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0,0.35,0.15);
uniform vec3 inside : source_color = vec3(0.01,0.0,0.02);
uniform float open = 1.0;
//NOISE
void fragment(){
	vec2 u = UV*2.0-1.0; u.y = -u.y;
	float tear = (fbm(vec2(u.x*5.0,TIME*0.05))-0.5)*0.55+(vnoise(vec2(u.x*22.0,3.0))-0.5)*0.22;
	float w = max(0.0,1.0-u.x*u.x*1.15)*0.62*open;
	float d = w*(1.0+0.6*(vnoise(vec2(u.x*11.0,9.0))-0.5))-abs(u.y-tear*0.55);
	float in_a = smoothstep(0.0,0.03,d)*step(0.002,open);
	float rim = exp(-abs(d)*(in_a>0.5?16.0:34.0))*smoothstep(0.0,0.12,w);
	float far = exp(-max(-d,0.0)*7.0)*0.18*smoothstep(0.0,0.2,w);
	vec2 sq = UV*vec2(150.0,38.0); vec2 si = floor(sq); float sh = hash21(si);
	float st = smoothstep(0.16,0.02,length(fract(sq)-0.25-0.5*vec2(fract(sh*37.0),fract(sh*91.0))))*step(0.8,sh)*(0.1+0.4*fract(sh*13.0));
	vec3 c = mix(color*1.2, inside+vec3(st)*vec3(0.7,0.6,1.0)+color*0.10*fbm(u*vec2(5.0,3.0)+TIME*0.03), in_a*(1.0-rim*0.8));
	float edge = smoothstep(1.0,0.85,abs(u.x))*smoothstep(1.0,0.8,abs(u.y));
	ALBEDO = c; ALPHA = clamp(max(in_a, rim*0.9+far),0.0,1.0)*edge;
}
"""

## A tall gate of light: "open" goes from a hair-line to the full width.
const PORTAL := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(1.0,0.85,0.55);
uniform float open = 0.0;
//NOISE
void fragment(){
	vec2 u = UV*2.0-1.0; u.y = -u.y;
	float arch = smoothstep(0.98,0.8,length(vec2(u.x*0.95,max(u.y,0.0))))*smoothstep(-1.0,-0.94,u.y);
	float w = open*0.95; float x = abs(u.x);
	float core = smoothstep(w+0.012,w*0.7,x)*step(0.001,open);
	float edge = exp(-max(x-w,0.0)*7.0)*min(open*4.0,1.0)*0.6;
	float n = 0.75+0.35*fbm(vec2(u.x*4.0,u.y*2.0-TIME*0.35));
	ALBEDO = mix(color,vec3(1.0,0.97,0.9),core*0.6); ALPHA = clamp((core*n+edge)*arch,0.0,1.0);
}
"""

## Laid over a character: a rim of light, or the whole body turned into light.
const OVERLAY := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 glow_color : source_color = vec3(1.0,0.9,0.7);
uniform vec3 rim_color : source_color = vec3(1.0,0.8,0.5);
uniform float solid = 0.0;
uniform float rim = 0.0;
void fragment(){
	float f = pow(1.0-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0),2.6);
	float r = f*rim;
	float s = clamp(solid*(0.75+f)+max(solid-0.75,0.0)*2.0,0.0,1.0);
	ALBEDO = mix(rim_color,glow_color,clamp(s*1.5,0.0,1.0))*(1.0+solid*2.2);
	ALPHA = clamp(max(r,s),0.0,1.0);
}
"""

static func shader(id: String) -> Shader:
	if _cache.has(id):
		return _cache[id] as Shader
	var src: String = ""
	match id:
		"sky": src = SKY
		"water": src = WATER
		"cloudsea": src = CLOUDSEA
		"ground": src = GROUND
		"floor": src = FLOOR
		"particles_add": src = PARTICLES.replace("//BLEND", "blend_add")
		"particles_mix": src = PARTICLES.replace("//BLEND", "blend_mix")
		"halo": src = HALO
		"shaft": src = SHAFT
		"portal": src = PORTAL
		"overlay": src = OVERLAY
		"horde": src = HORDE
		"comet": src = COMET
		"rift": src = RIFT
	var s := Shader.new()
	s.code = src.replace("//NOISE", NOISE)
	_cache[id] = s
	return s

static func material(id: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(id)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m
