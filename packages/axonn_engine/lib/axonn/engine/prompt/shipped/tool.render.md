<!-- prompt: description -->
Screenshot an HTML file from your workspace and look at it. With no options it renders at a desktop width (1280) and a phone width (360), from the top of the page down. Ask for widths (any of 320, 360, 390, 768, 1280, 1440, 1920, 3840) to check a small phone, a tablet or a 4K screen; for up to four scroll positions (each a fraction of the page's scrollable height, 0 is the top and 1 the bottom) to see scroll-driven motion mid-flight, one viewport per position; and for reduced_motion to check the page still reads with motion turned off. Optional, and each call is a turn: use it for one effect you cannot judge from the code, on a small test file. Deliver the page itself straight to your structured output, where the person watches it arrive. Screenshots are also saved under renders/.
<!-- prompt: path -->
The HTML file to render, relative to your workspace.
<!-- prompt: reduced_motion -->
Render with prefers-reduced-motion: reduce. Default false.
<!-- prompt: scroll -->
Up to four scroll positions, each a fraction of the scrollable height. Default: the top.
<!-- prompt: widths -->
Viewport widths in CSS pixels. Default [1280, 360].
<!-- prompt: description_run -->
Screenshot a page of the running application you are changing and look at it. Give the route, such as /menu. With no options it renders at a desktop width (1440) and a phone width (390), from the top of the page. Ask for widths (any of 320, 360, 390, 768, 1280, 1440, 1920, 3840) and for reduced_motion as you need. The platform takes the screenshots inside your sandbox; you get no browser and can render nothing but this application's own pages. Use it to see the look you must match before you change a page, and to check the page after. Screenshots are also saved under {{ look_dir }}/.
<!-- prompt: route -->
The page's path in this application, starting with a single /, such as /menu.
