# Spam Classifier

A Naive Bayes spam filter written in Zig. Builds bag of words models from
the Enron-Spam dataset (one for spam one for ham), then scores the email by comparing
log-likelihood of its words under each model.

## Requirements
- [Zig](https://ziglang.org/download/) 0.16 or newer
- [The Enron-Spam](https://aueb.gr/users/ion/data/enron-spam) dataset, folders `enron1` to `enron6`

## Building and Running
1. clone the repo
```sh
git clone https://github.com/potatoSalad21/spam-filter
cd spam-filter
```

2. Download the `enron1` to `enron6` archives from the
[dataset page](https://aueb.gr/users/ion/data/enron-spam) and extract them
into the project root, so the layout looks like this:

```
   .
   ├── build.zig
   ├── src/
   ├── enron1/
   │   ├── ham/
   │   └── spam/
   ├── ...
   └── enron6/
       ├── ham/
       └── spam/
   ```
The program reads the data using relative paths, so it must be run from the project root.

3. Build and run
```sh
zig build -Doptimize=ReleaseFast --release=fast run
```

enron1 to enron5 are used for training. The email being classified is hardcoded in main.zig
to one from enron6/spam, change that to different path to test.
