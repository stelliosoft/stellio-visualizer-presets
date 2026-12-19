// pc of the frame: x pressure, yz velocity with the pressure taken out, in screen heights a second
vec2 to_uv(vec2 v) { return vec2(v.x / (u_screen_res.x / u_screen_res.y), v.y); }
