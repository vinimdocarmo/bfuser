# bfuser

bfuser is a Blood port of the Rust `fuser` userspace filesystem library.

## Language

**Reference revision**:
The fixed revision of `fuser` against which **Full parity** is assessed.

**Full parity**:
Every public capability in the **Reference revision** has a Blood equivalent, with matching observable behavior for kernels and filesystem authors wherever the reference supports that capability.

**Filesystem author**:
The developer who uses the library to implement a filesystem.

**Request**:
An operation the kernel or mount backend asks a filesystem to perform.

**Reply**:
The outcome of a **Request** that expects an answer.

**Connection**:
The transport that delivers complete **Requests** to a **Session** and carries framed **Replies** back to the kernel. A **Connection** belongs to an owned mount or an external source.

**Session**:
The serving lifecycle that negotiates with the kernel, dispatches **Requests**, sends **Replies**, and coordinates teardown over a **Connection**.

**Mount owner**:
The component that establishes or detaches a mount and cleans up its **Mount helper**, separately from the **Session** serving its **Connection**.

**Mount helper**:
A system program that establishes a filesystem mount on behalf of the filesystem process and returns the connection it created.

**Fetched dependency**:
A Blood package installed from a Git revision into another Blood project.

**Parity matrix**:
The record of each in-scope capability’s required **Full parity** evidence and its outcome.
