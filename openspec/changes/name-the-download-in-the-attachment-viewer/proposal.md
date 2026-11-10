## Why

VetinOS BUG-070 (axonn/slava-ux-mvp): the attachment viewer's "Open the file" downloaded a TXT. The owner's comment: open what the browser can show (txt, pdf) in the preview; otherwise the label must say it downloads.

## What Changes

- The viewer's file link carries `data-download-label` ("Download the file", with a Russian translation), which the product's viewer hook shows for files it cannot preview inline.
