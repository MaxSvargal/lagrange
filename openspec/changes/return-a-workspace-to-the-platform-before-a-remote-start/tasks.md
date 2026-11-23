## 1. Owner decisions

- [ ] 1.1 {no-behavior: a recorded owner decision} Approve the reverse hand-off before a remote start, or name another route.

## 2. Reverse hand-off

- [ ] 2.1 Return a workspace's entries to the platform account before `start_or_launch/2` places the sandbox on a remote gateway; oracle: a workspace with a 0600 file owned by a sandbox uid starts on a gateway that sees it as the platform account.
- [ ] 2.2 Name an unreadable environment file in the start's failure detail; oracle: the operation record of a start whose env file is unreadable names that file.
