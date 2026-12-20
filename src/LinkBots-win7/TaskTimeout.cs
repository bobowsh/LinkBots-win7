using System;
using System.Threading.Tasks;

namespace LinkBotsWin7
{
    /// <summary>.NET Framework 4.8 has no Task.WaitAsync; this is the small timeout wrapper the shell uses.</summary>
    public static class TaskTimeout
    {
        public static async Task<T> WithTimeout<T>(Task<T> task, TimeSpan timeout)
        {
            var delay = Task.Delay(timeout);
            var finished = await Task.WhenAny(task, delay).ConfigureAwait(false);
            if (finished != task)
            {
                throw new TimeoutException("等待超时（" + (int)timeout.TotalSeconds + " 秒）");
            }
            return await task.ConfigureAwait(false);
        }
    }
}
