local lgi = require("lgi")
local Gdk = lgi.require("Gdk", "3.0")
local GdkPixbuf, cairo = lgi.GdkPixbuf, lgi.cairo

return function(svg)
    local loader = assert(GdkPixbuf.PixbufLoader.new_with_type("svg"))
    assert(loader:write(svg))
    assert(loader:close())
    local pixbuf = assert(loader:get_pixbuf())
    local surface = cairo.ImageSurface.create(cairo.Format.ARGB32, pixbuf.width, pixbuf.height)
    local cr = cairo.Context(surface)
    Gdk.cairo_set_source_pixbuf(cr, pixbuf, 0, 0)
    cr:paint()
    return surface
end
