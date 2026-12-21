layout(location=0) in vec2 a_quad_pos;
out vec3 v_color;
out float v_d;
vec2 point(int i,float z,out vec3 light) {
    float a = float(i)*0.024543693;
    vec4 s = stvis_fetch(u_vpass_0,ivec2(i,int(z*99.0)));
    int row = int(z*99.0);
    s.x = 0.5*s.x+0.25*(stvis_fetch(u_vpass_0,ivec2((i+255)%256,row)).x+stvis_fetch(u_vpass_0,ivec2((i+1)%256,row)).x);
    float t = s.w;
    float motion = smoothstep(0.0,1.0,stvis_fetch(u_vpass_0,ivec2(0,100)).x);
    float x = cos(a), y = sin(a);
    float ripple = sin(7.0*a+2.0*t-9.0*z)+0.55*sin(13.0*a-3.0*t+15.0*z)+0.26*sin(27.0*a+t-29.0*z);
    ripple *= motion;
    float r = 0.174/(1.0-0.88*z);
    float lift = (0.18+0.65*abs(x)+0.17*y)*s.x;
    float crest = (0.055+0.945*smoothstep(-0.6,0.1,y))*lift;
    float height = stvis_param(0)*(0.09+0.42*z)*crest;
    vec2 pos = vec2(x,0.87*y)*r*(1.0+0.075*ripple+0.085*s.y);
    pos.y += height+0.014*ripple*(0.2+s.z*0.6)+0.014*motion*sin(t+3.0*z)-0.025;
    pos.x += 0.024*motion*sin(1.3*t+z*4.0)+0.13*height*sin(a*4.0+t+z*6.0);
    vec3 c = mix(vec3(1.0,0.19,0.85),vec3(0.29,0.028,1.0),smoothstep(0.0,0.52,z));
    c = mix(c,vec3(0.015,0.57,1.0),smoothstep(0.59,0.97,z));
    float glint = 0.58+0.42*sin(77.0*z+1.5*sin(23.0*z+t)-4.0*t+2.0*ripple);
    light = c*(0.04+2.8*glint*glint)*(0.10+0.85*s.y+1.5*crest)*(0.14+0.85*exp(-z*7.0)+0.42*max(-y,0.0));
    vec3 resting = c*(0.004+0.31*exp(-z*9.0))*(0.56+0.44*cos(63.0*z));
    light = mix(resting,light,motion);
    return pos;
}
void main() {
    int i = gl_InstanceIndex%256;
    float z = float(gl_InstanceIndex/256)/float(u_count/256);
    vec3 ca,cb;
    vec2 a = point(i,z,ca), b = point((i+1)%256,z,cb);
    vec2 dir = normalize(b-a+vec2(0.0000001));
    float w = max(1.25/min(u_resolution.x,u_resolution.y),0.002+0.005*z*z);
    float f = 0.5+0.5*a_quad_pos.x;
    vec2 pos = mix(a,b,f)+vec2(-dir.y,dir.x)*a_quad_pos.y*w;
    v_d = a_quad_pos.y;
    v_color = mix(ca,cb,f);
    gl_Position = vec4(2.0*pos*min(u_resolution.x,u_resolution.y)/u_resolution,0,1);
}
