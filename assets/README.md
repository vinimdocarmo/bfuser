# bfuser logo assets

## GitHub README header

Put both header SVGs in `assets/` in the repository and add this to the README:

```html
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/header-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="assets/header-light.svg">
  <img alt="bfuser" src="assets/header-light.svg" width="480">
</picture>
```

Both headers have transparent backgrounds. `header-dark` is for dark themes and `header-light` is for light themes. PNG versions are also included.

## Other assets

- `icon-small.svg`: transparent icon, with PNGs at 32, 64 and 128 px.
- `icon-medium.svg`: transparent icon using the original website vector, with PNGs at 256 and 512 px.
- `avatar.svg` and `avatar-512.png`: icon on a near-black rounded square.
- `x-post.png`: 1600 × 900 image for X.

The wordmark uses Mona Sans (SIL Open Font License), converted to vector paths.
