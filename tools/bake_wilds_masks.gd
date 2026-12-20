extends SceneTree
var doc := ""
func stroke(a:Vector2,b:Vector2,r:float,value:float):
    var n = (b-a).normalized().orthogonal()*r
    var c = a.lerp(b,.42)
    doc += '<path fill="#%s" d="M%.1f %.1f Q%.1f %.1f %.1f %.1f Q%.1f %.1f %.1f %.1fZ"/>' % [Color(value,value,value).to_html(false),a.x,a.y,c.x+n.x,c.y+n.y,b.x,b.y,c.x-n.x,c.y-n.y,a.x,a.y]
func _initialize():
    seed(12349)
    for name in ["spruce","leaf"]:
        doc = '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512">'
        var pine = name=="spruce"
        stroke(Vector2(256,-40),Vector2(256,485),12,.3)
        for j in (35 if pine else 17):
            var t = j/(35.0 if pine else 17.0)
            var base = Vector2(256,13+405*t)
            var side = 1 if j%2==0 else -1
            var end = base+Vector2(side*(208-147*t)*randf_range(.74,1.09),randf_range(51,115)*(1-.48*t))
            stroke(base,end,8,.48)
            for k in (43 if pine else 14):
                var a=base.lerp(end,randf())
                var dir=(end-base).normalized().rotated(randf_range(-1.36,1.36))
                var b=a+dir*(randf_range(19,42) if pine else randf_range(34,78))
                b=b.clamp(Vector2(9,9),Vector2(503,503))
                var value=randf_range(.49,1.)
                stroke(a,b,randf_range(3,8) if pine else randf_range(20,42),value)
                if not pine:stroke(a,a.lerp(b,.84),2,value*.62)
        doc+="</svg>"
        var img=Image.new()
        assert(img.load_svg_from_string(doc)==OK)
        img.fix_alpha_edges()
        img.generate_mipmaps()
        var texture=ImageTexture.create_from_image(img)
        assert(ResourceSaver.save(texture,"res://assets/environment/wilds/"+name+".res",ResourceSaver.FLAG_COMPRESS)==OK)
    quit()
